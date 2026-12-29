# Compiler internals

What sits under the language surface: concretized expressions and types,
representations, overload resolution, lowering to LLVM IR, compilation, the JIT,
and Rhombus interop. Paths are under `pille-lib/pille/` unless noted. Read
`kernel.md` first for the surface these implement.

Note that several pieces live outside `private/concretize/`: the concrete `Type`
subclasses are in `kernel/core_types.rhm` and `kernel/struct.rhm`,
`resolve_overload` is in `kernel/method_call.rhm`, and memory layout comes from
`runtime/sizer.rhm`.

## Concretized expressions (`private/concretize/expr.rhm`)

A Pille expression macro expands to Rhombus code that, when run during
concretization, produces an `Expr`:

- `Expr.Rvalue(~type, ~lower: (env) -> maybe(llvm.Value))`.
- `Expr.Lvalue(~type, ~lower_coordinates: (env) -> Any, ~lower_read: (env,
  coords) -> maybe(llvm.Value), ~lower_write: (env, coords, value) -> ~any)`.
  Its `lower_rvalue` reads at freshly computed coordinates. Coordinates are
  computed once per access, so a read-modify-write (`:=` on a property, an
  `inout` argument) evaluates the subexpressions once. What they are depends on
  the lvalue: an `AllocaInst` for a variable, the receiver's own coordinates for
  a property whose writer takes the receiver `inout`, `[receiver, keys...]` for
  indexing.
- `expr.unpack_rvalue()` returns `values(type, lower)`.

**`env`** is an immutable `Map` extended functionally (`env ++ {k: v}`) while
lowering. Keys are uninterned symbols for Pille locals (mapped to an SSA value,
an `AllocaInst` for `var`s and `inout` arguments, or `#false`), labeled blocks'
names (their entry `BasicBlock`), and gensym keys for `break` handlers. It isn't
the implicit environment, which is a concretization-time parameter
(`ImplicitKey.current_env` in `concretize/implicit.rhm`).

**`#false` as an LLVM value means "no run-time value"**: the type's
representation is erased (`Void`, `Never`, `Specl(_)`, aggregates with no sized
parts). Erased parameters are left out of LLVM signatures, callers pass
`#false` for them and it's filtered out, and `packing.pack` drops `#false`
elements. A value of a non-erased type must never be `#false`.

Concretize subexpressions and resolve overloads and coercions **at
concretization time**, outside the lowering closure; then call the extracted
closures inside it:

```rhombus
let (x_type, x_low) = x.unpack_rvalue()
// ... resolve overloads using x_type here ...
Expr.Rvalue(~type: result_type, ~lower: fun(env): ... x_low(env) ...)
```

## Types (`concretize/type.rhm`, `kernel/core_types.rhm`, `kernel/struct.rhm`)

`Type` is abstract and compared by identity. Instances are interned **per
compiler** (`PerCompiler`, which needs `Compiler.require_current()`), so types
can only be built while a compiler is current, `===` is type equality, and a
type must never be cached outside its compiler.

| Type | Notes |
| --- | --- |
| `VoidType`, `NeverType` | erased |
| `BooleanType` | `Bits(1)`; crosses to Rhombus as one byte |
| `IntType(w)`, `UIntType(w)` | `Bits(w)`; cross as whole bytes (assumes little-endian; see the FIXMEs) |
| `FloatType`, `DoubleType` | |
| `SpeclType(value)` | a compile-time value; erased; crossing from Rhombus checks the value is `==` |
| `TupleType(elements)` | laid out with `lowering.packing.layout`; exposes `slots` |
| `SimdType(elem, n)` | the element needs a scalar representation |
| `RawPtrType` | `Pointer(0)`; locks GC-managed objects passed from Rhombus for the duration of the call |
| `InitExprType(selector, args)` | the type of `.{...}`, `.(...)`, `.name` |
| `StructType(species, specl_args)` | every `struct` (`Ptr`, `Slice`, `Range`, `Complex`, ...); field types computed lazily |

Subclasses implement `compute_repr()` and, to cross to Rhombus,
`compute_rhombus_interop()`, which returns a `Type.RhombusInteropSpec` (byte
size, Rhombus-side read and write functions on a frame, and IR-emitting read and
write lowerers). The default raises a recoverable "Rhombus interop unsupported".
Struct types implement interop through their `$to_rhombus` and `$from_rhombus`
methods instead.

## Representations (`concretize/repr.rhm`)

`Repr.Erased` (`Void`, `Never`) or `Repr.Sized`: scalars (`Bits(w)`,
`FloatingPoint`, `Pointer(addrspace)`), `Simd`, `Array`, `Tuple`. Reprs are
interned globally. `repr.llvm_type(ctx)` must get the LLVM context being lowered
into (`builder.context`); never cache an `llvm.Type` or `llvm.Value` across
functions, since each function is lowered in its own context.

`lowering.packing.layout(reprs)` decides aggregate layout: any `Never` makes the
whole thing `Never`; zero sized elements give `Void`, one gives that element
itself (`Slot.self`), more give a `Repr.Tuple`. `packing.get`, `set`, and `pack`
work on the resulting slots. Sizes and alignments (`byte_size`, `byte_align`,
`byte_stride`) come only from `runtime/sizer.rhm`, from the target's data
layout.

## Overloads (`concretize/overload.rhm`, `concretize/specl_overload.rhm`)

- A **selector** is an interned symbol for `x.m(...)`, an uninterned symbol for
  a `$name` unique member, or `ReadSelector(sym)`/`WriteSelector(sym)` for
  properties.
- `Overload.register(~selector, ~priority, ~concretizer)` adds to the
  overload table, a Rhombus parameter, keeping overloads in a linear extension
  of the priority order. Modules call it when they're instantiated.
- A concretizer gets `(receiver_type, arg_types)` and returns
  `Overload.Concretized(~result_type, ~inout_mask, ~lower_call)`, or rejects.
  `lower_call(env, explicit_vals)` gets `[receiver, args...]` (with `#false` for
  erased ones) and returns `[result, updated_inout, ...]`; bit 0 of the mask is
  the receiver, bit i is argument i − 1.
- `Overload.dispatch` tries overloads in order:

  | Concretizer outcome | Dispatch |
  | --- | --- |
  | `reject(reason)` | skips it, keeping a `reject.Candidate(srcloc, reason)` for the final `reject.NoApplicableOverload` |
  | throws any exception, `Rejection` included | propagates it at once |

  After a match, it runs the concretizer of each later overload that isn't
  strictly lower in priority; if one also succeeds, that's an "overload
  ambiguity" error. So concretizers run for their side effects even during
  ambiguity checks, and an exception from an unrelated overload aborts the
  whole dispatch: signal "doesn't apply" with `reject`.
  Specl overloads are the same, except that ambiguity is an error only if the
  results differ.
- `resolve_overload` (`kernel/method_call.rhm`) tries the specl overloads first
  when the receiver and all arguments are `Specl` values, then the regular ones.
- **A `Compiler` snapshots both tables when it's constructed.** Overloads
  registered later are invisible to it (see `testing.md`).

Priorities (`concretize/priority.rhm`, `kernel/priority.rhm`): `~higher_than`
and `~lower_than` links, closed transitively; the kernel form checks for
contradictions at expansion time. `Priority.new_automatic()` is above
`fallback` only.

## Errors and caches

- **`reject(reason)`** (`concretize/rejection.rhm`) means "doesn't concretize
  here" (no overload, incompatible types, not assignable, binding failed). It
  escapes to the nearest `reject.recover: body | reason_bind: fallback`, which
  is how dispatch tries something else. A reason that no case matches, or that
  a case's body rejects with, goes on to the next enclosing `reject.recover`.
  With none left, `reject` calls `reason.report().throw()`, which throws a
  `Rejection` (an `Exn.Fail` with source locations).
- **A definite error throws right away**, with `error(~exn: Rejection, ...)`:
  ambiguity, a dependency cycle, `specl.error`, a `$coerce_to` whose result
  isn't the destination type, misuse of `inout`. Never catch `Rejection` to
  recover. Dependency cycles must stay definite: if dispatch could recover
  from one, a recursive function with a fallback case would silently pick the
  fallback, depending on where concretization started.
- A reason is a class that implements `reject.Reason`, with the relevant values
  as fields and a `report` method that returns a `reject.Report` (message,
  clauses, causes, locations) as plain data. An enclosing reason nests or
  adjusts the reports of its causes (`report with (message = ...)`).
  `reject.Report` takes its clauses as trailing arguments, like `error`.
- Define exported reasons, and helpers for them, as extensions of the `reject`
  namespace (`class reject.IncompatibleTypes(...)`), unless they're already in
  another one, and export them with `export only_space namespace: reject`.
  Reasons that are private to their module are plain classes (`NotAssignable`).
- `concretize/candidate.rhm` has the reasons for a rejected overload:
  `reject.Candidate.WrongReceiver`, `.WrongArity`, `.WrongArgument`, and
  `.BodyRejected`. Concretizers that run through several of these stages use
  `reject.Candidate.staged`, whose `enter_stage(wrap)` says how to wrap later
  reasons. Check the receiver first, then the arity, then the arguments, because
  `reject.NoApplicableOverload` leaves out candidates whose receiver is the
  wrong kind of thing altogether. A receiver for which only a nested pattern,
  side condition, or `where` failed (a `reject.PartialMatch`) is still listed. A
  hand-written concretizer rejects with `reject.Candidate.WrongReceiver()`
  itself.
- `reject.IncompatibleTypes` and `reject.NoUnifiedType` list only near misses:
  candidates whose signature matched. The reason objects always hold every
  candidate.
- Don't let a `reject` escape a `delay` that's being forced: the promise stays
  marked as running, and forcing it again fails as reentrant.
- `concretize/caches.rhm` is only a get-or-compute protocol; the storage is in
  type fields and compiler attributes. While a computation runs, its slot is
  marked busy, and reentering it raises "dependency cycle during
  concretization". A **rejection's reason is stored, and every later lookup
  rejects with it again**; an exception clears the slot. So a cached computation must not
  depend on dynamic context, which is why struct fields, interop, and coercions
  are computed under `ImplicitKey.with_empty_env`.

## Functions and methods (`kernel/fun.rhm`, `kernel/method.rhm`)

`fun f` is a zero-field (so erased) struct with a `$call` method, and every
`method` registers an overload through `define_overload` in `method.rhm`. Its
concretizer matches the signature (specl bindings, implicits, `~when`,
`~where`), then:

- **`~transparent`**: concretizes the body anew at every call and inlines it
  (`inout` arguments are spilled to allocas in the caller's entry block).
- **Otherwise**: one LLVM function per `[receiver_type, arg_types]`, cached per
  compiler, made with `lowering.create_internal_function`:
  - **with a declared result type**, the body is concretized lazily, when the
    function's bitcode is first needed at link time. Recursion works, and errors
    in the body surface from the JIT link rather than at the call.
  - **without one**, the body is concretized eagerly to learn its type, so a
    recursive call is a dependency cycle, and a rejection from the body
    makes the overload inapplicable.

A non-transparent body starts with an empty implicit environment; `using`
parameters are resolved at the call site and passed as extra arguments.

`create_internal_function` (`lowering.rhm`) uses `fastcc` by default, drops
erased parameters, returns the result packed together with the `inout`
outputs, and returns a closure that emits the call (declaring the callee in the
current module if needed; for a `Never` result it emits `unreachable` and calls
`signal_termination()`).

## Lowering (`lowering.rhm`)

- `builder()` is the current `llvm.Builder`, set by `with_builder(b, thunk)`.
- **Termination**: after emitting a terminator (`ret`, `br`, `unreachable`),
  call `signal_termination()`, which escapes to the nearest
  `handle_termination(~terminated, ~unterminated, thunk)`. That calls
  `terminated()` if the thunk escaped and `unterminated(results...)` otherwise.
  Never emit code after a terminator. `if` uses this to create its merge block
  only when a branch falls through; function bodies install one around the
  body.
- `name(value, name)` names an LLVM value unless it's `#false` or already named.
- `packing` (above) and `create_internal_function` (above).
- A labeled block's `continue` adds PHI incoming values positionally, so the
  block's PHIs must come first in its entry block, in argument order.

## Compilation and the JIT (`private/runtime/`)

- **`Compiler`** (`compiler.rhm`) holds the target, optimization settings, UB
  policy, data layout and `Sizer`, the overload snapshots, and
  `using_hosted_execution`. All per-compiler state lives in its attributes
  (`get_attr`, `set_attr`, `get_or_init_attr`; `PerCompiler()` makes a key).
  `retain(obj)` keeps an object alive as long as the compiler.
  `Compiler.current` is a parameter, and `require_current()` errors without one.
- **`define_function(sym, lower_type, concr_lower_body)`** sets up two lazy
  steps. The first concretizes and lowers the body into a fresh LLVM context and
  module (the function gets `hidden` visibility), verifies it, and saves bitcode,
  noting which `pille.*` functions it calls. The second links in the bitcode of
  all transitive callees as `available_externally` (so they can be inlined),
  runs `default<O3>`, and compiles to an object.
- **Symbols**: `gen_native_symbol(name)` returns `pille.<n>`; the readable name
  (`T.m(A, B)#k`) only appears in logs.
- **C library functions.** The allocation primitives (`kernel/prim/alloc.rhm`)
  declare `malloc`, `aligned_alloc`, and `free` by name, without attributes, in
  the module they lower into. Only `pille.*` declarations count as
  dependencies, so the JIT resolves these from the host process (LLJIT links
  the process's symbols by default). `default<O3>` infers their attributes
  (`allockind`, `allocsize`, `align`, ...) from the names, and the declarations
  must keep the C prototypes for that (`size_t` is the data layout's intptr
  type). LLVM may also elide an allocation whose pointer doesn't escape (a
  `malloc` and its `free`), folding the check of its result for null as if it
  had succeeded.
- **`JitLinker`** (`jit_linker.rhm`) wraps ORC's LLJIT. `function_pointer(sym)`
  adds the object for `sym` and its dependencies, then looks it up. Its finalizer
  disposes the LLJIT and with it the code, so keep the linker reachable while
  its code can run (`hosted.rhm` uses `Function.black_box(linker)`). A lazy
  concretization error raised here is cached by the promise, so the symbol stays
  broken for the life of that compiler; `hosted.configure_jit` replaces it.
- **`global_jit.rhm`** owns the only `Compiler` in the tree: one global
  linker behind a semaphore. `with_jit_linker(thunk)` creates it on first use
  and runs `thunk` inside a critical section with `Compiler.current` set;
  `configure_jit` replaces it. There's no standalone driver yet.

**Locking.** Compiler state isn't thread-safe. Concretization, specl
evaluation, type construction, and compilation must happen inside
`with_jit_linker` (the testsuite evaluates its guards there for this reason).
The critical section disables breaks, so a long compile can't be interrupted,
and the lock isn't reentrant. Compiled code runs after the lock is released.

## Rhombus interop (`runtime/rhombus_interop.rhm`, `hosted.rhm`)

- Calls in either direction pass a byte buffer, the frame: arguments at
  consecutive offsets without padding, the result at offset 0 (overlapping the
  arguments), all accessed with alignment 1. Entry stubs and callbacks use the
  C calling convention with signature `void(ptr frame)`.
- `RhombusToPilleAdapter` builds the `hosted.pille` entry: it allocates the
  frame, writes arguments with each type's interop spec, calls the stub, reads
  the result, and runs registered cleanups (such as unlocking objects).
- `PilleToRhombusAdapter` and the `rhombus` form make callbacks. The callback is
  created and retained when the form is concretized, and its address is baked
  into the IR as a constant.
- An exception raised in a callback, including a panic, unwinds through the
  Pille frames to the `hosted.pille` call, without running anything in them.
- `hosted.pille` compiles its body eagerly, once per distinct list of `specl`
  argument values, caching the result in the compiler's attributes under a key
  unique to the form.

## Known rough edges

TODO and FIXME comments worth knowing about: `define_overload` in
`kernel/method.rhm` ("This is terrifying, fragile, ..."), the little-endian
assumption in `IntType`/`UIntType` interop, the link-order FIXME and the missing
early simplification and global-variable dependencies in
`Compiler.define_function`, and capture of expression bindings in
`concretize/implicit.rhm`. Every object recompiles the bitcode of all its
transitive callees, which costs compile time.
