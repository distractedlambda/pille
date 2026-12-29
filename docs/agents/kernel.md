# Writing language features on the kernel

Most of Pille's language is library code in `pille-lib/pille/private/*.rhm`,
written in `#lang pille/private/kernel`. This file describes that language and
the patterns the feature modules follow. `compiler.md` covers what the
definition forms turn into underneath.

## The kernel language

`pille-lib/pille/private/kernel.rkt` defines the language (`kernel.rhm` is only
its `lang_bridge` stub). What it binds:

- **Pille in the default spaces.** It renames `pille_expr` to `expr`,
  `pille_fun` to `fun`, and `pille_operator` to `operator`. So in a feature
  module, `expr.macro` defines a *Pille* expression macro, `fun` defines a Pille
  function, and at `meta`, `expr_meta` is `pille_expr_meta`.
- **Rhombus only for plumbing.** `import`, `export`, `module`, `namespace`,
  `alias`, `decl`, `meta`, `syntax_parameter`, `operator_order`, `space`, all of
  `rhombus/static` at phase 1, and Rhombus's `defn` renamed to `global_defn`
  (so table-driven definition macros are `global_defn.macro`). Rhombus
  expressions aren't bound at phase 0; see the escapes below.
- **Definition forms**: `method`, `property`, `coercion`, `unify`, `struct`,
  `implicit`, `priority`, `unique_member`, and the `specl.` forms (`specl.def`,
  `specl.fun`, `specl.method`, `specl.property`, `specl.annot`,
  `specl.operator`).
- **Namespaces** `specl`, `ub`, `Simd`, and the spaces with macro definers:
  `specl_expr`, `specl_bind`, `specl_annot`, `labeled_expr`, `local_defn`,
  `implicit`.
- **Core types and forms**: `Void`, `Never`, `Boolean`, `Int`, `UInt`, `Float`,
  `Double`, `Specl`, `Tuple`, `AnyTuple`, `Simd`, `RawPtr`, `InitExpr`; `if`,
  `let`, `var`, labeled blocks, `break`, `continue`, `::`, `:=`, `.`, `faux`,
  `specl(...)`, `type_of`, `rhombus(...)`, `using_hosted_execution`, `ub.*`;
  specl annotations such as `int`, `nat`, `pos_int`, `type`, `alignment`,
  `string`, `srcloc`, and the annotation forms `!`, `&&`, `||`, `maybe`,
  `matching` (`kernel/specl_annot_forms.rhm`).
- **`prim`**, the primitive operations. `main.rkt` re-exports the kernel
  `except: prim`, so only kernel-language modules can use them.

Much of what looks basic **isn't in the kernel**. It lives in sibling feature
modules, which a feature module imports as needed:

| Module | Provides |
| --- | --- |
| `generic_ops.rhm` | the arithmetic, bitwise, shift, and comparison operators; `abs`, `sqrt`, `floor`, ...; `mul_add`; `in`/`∈`, `⊆`, `!`, `===` |
| `cond.rhm` | `cond`, `when`, `unless`, `&&`, `||`, `all`, `any` |
| `panic.rhm` | `panic` |
| `specl_ops.rhm` | specl `min`, `max`, `specl.error`, and the `.byte_size`, `.byte_align`, `.byte_stride`, `.bit_length` properties |
| `type_traits.rhm` | `BinaryInteger`, `Bitwise`, `Integral`, `FloatingPoint`, `Erased`, `CoercesTo`, `CoercesFrom` |
| `unify.rhm` | the specl function `unify(α, β)` |
| `iter.rhm`, `loop.rhm`, `range.rhm` | `for`, `while`, `..` (with `~step`) |

`pille-spmd-lib` is written in the public `#lang pille` instead, so it has no
`prim`. It has no overloads for slices: inside `spmd`, indexing a slice with a
`Varying` index fails with "no applicable overload", so code indexes the
slice's `ptr` instead (`tests/spmd/basics.rhm`).

### Escaping to Rhombus

- **At compile time**: the specl form `#%rhombus(arg, ...): body` runs Rhombus
  code on specl values and returns a specl value. The body has to import what it
  uses, Rhombus included:

  ```rhombus
  specl.fun is_erased(α :: type):            // type_traits.rhm
    #%rhombus(α):
      import:
        pille/concretize open
        rhombus/static open
      Type.repr(α) is_a Repr.Erased
  ```

- **At run time**: `rhombus(id = expr, id, ...) :: T: body` is a callback from
  compiled code into Rhombus. It only works under hosted execution (it fails
  concretization otherwise), the body also imports Rhombus itself, and without
  `:: T` the result is `Void`. `panic.rhm` uses it to raise `Panic`.

## Anatomy of a feature module

```rhombus
#lang pille/private/kernel

import:
  "cond.rhm" open
  "generic_ops.rhm" open
  "panic.rhm" open

//==============================================================================
method (lhs :: (Int(_) || Simd(Int(_), _)) as α).$add_unchecked(rhs :: α) :: α:
  prim.add_nsw(lhs, rhs)
```

- Methods, properties, coercions, and unification rules **register overloads
  when the module is instantiated**, so they work without being exported. Export
  only names: structs, functions, macros, `specl.def`s, annotations.
- A **new module must be added to the `reexport:` list in
  `pille-lib/pille/main.rkt`** (kept alphabetical), or its overloads never
  register in user programs.
- Separate each group of overloads with a `//====...` line. Type metavariables
  are Greek letters: α, β, γ for operand types, σ for a coercion's source, δ for
  its destination, φ for the receiver's own type, τ for one bound by `where`.
  Widths are `w`.
- Name what a pattern matched with `pat as id` (`!Erased as α`,
  `PtrTo(_) as φ`), not `id && pat` (`α && !Erased`, `φ && PtrTo(_)`). The
  latter is an older style that's being phased out, though much of the code
  (and some examples below) still uses it.

## Definition forms

### `method` and `property`

```rhombus
method (lhs :: BinaryInteger as α).$add(rhs :: α) :: α: ...
property (specl RawPtr).null :: RawPtr: prim.zeroes(RawPtr)     // RawPtr.null
property (ptr :: PtrTo(_)).raw :: RawPtr: ptr.$ptr_raw
property (inout ptr :: φ && PtrTo(_)).raw := (new_raw :: RawPtr):
  ptr := φ.from_raw(new_raw)
```

- Parameters (the receiver included) are `x`, `x :: pat`, `inout x :: pat`,
  `specl pat` (a compile-time argument: matches `Specl(pat)`, so
  `(specl RawPtr)` makes a method on the type itself), or
  `using implicit_name [~as id] [:: pat]`.
- **`:: pat` on a parameter is a specl binding pattern matched against the
  argument's type. It never coerces.** An `Int(8)` argument doesn't match
  `x :: Int(16)`; generic operators get around this with a `unify` fallback case
  (below), and other callers convert explicitly (`x :: T`, `ptr.raw`). A
  literal argument (a `Specl`) doesn't match `x :: USize` either, so to accept
  one, take `x :: CoercesTo(USize)` and coerce in the body
  (`let size :: USize = size`, as `RawPtr.alloc` does).
- `:: T` after the parameter list is the result type, and the body is coerced to
  it. **Declare it** unless the result type has to be inferred: recursion needs
  it (otherwise "dependency cycle during concretization"), and it makes the body
  concretize lazily (see "Dispatch" below).
- Options: `~when test`, `~where pat = expr` (both evaluated in specl; a false
  `~when` or failed `~where` makes the overload not apply), `~priority name`,
  `~transparent` (inline the body at each call, and let it see the caller's
  implicits; otherwise each distinct signature becomes one LLVM function).
- `.name` selectors are global interned symbols, shared across all modules.
  `.$name` selectors are `unique_member`s (below).

### `fun`

`fun f(x :: UInt(_), y): body` defines a zero-field struct whose `$call` method
holds the cases, so `f(x)` is `f.$call(x)`. A function with several cases tries
them **in order**: each case gets a priority strictly lower than the one before,
so they never conflict.

```rhombus
fun range_check                                         // slice.rhm
| (s :: AnySlice, specl i :: neg_int):
    specl.error("negative slice index")
| (s :: AnySlice, i :: Integral):
    unless ub.allowed || i ∈ s.indices
    | panic("slice index out of bounds")
```

`fun` takes `~name` and, per case, `~when`, `~where`, and `~transparent`, but
not `~priority`.

### `coercion` and `unify`

```rhombus
coercion (specl value :: int) :: Int(width) as α:       // int.rhm
  ~when value.bit_length < width
  prim.constant_int(α, value)

unify(PtrMut(α), Ptr(α)): Ptr(α)                        // pointer.rhm
unify(PtrTo(_), RawPtr): RawPtr
```

- `coercion` is sugar for a `$coerce_to` method. The body's type must be exactly
  the destination, and there can't be `inout` parameters.
- Coercions apply where a value meets a type: `x :: T`, `let x :: T = ...`,
  result types, struct field initializers, assignment, `if` branches. Not when an
  argument is matched against a parameter pattern.
- The `unify(A, B): T` definition form adds a specl `$unify_with` rule; the specl
  function `unify(α, β)` (`unify.rhm`) tries both argument orders, so write each
  rule in one direction only. The binary operators call `unify` when the operand
  types differ (see below), and so do `if` branches.
- A `unify` rule changes what mixed-type operators mean. With the `RawPtr` rule,
  `p == r` and `p - r` (a typed `p`, a raw `r`) compare and subtract as
  `RawPtr`s, so `p - r` is a difference in bytes, while `p - q` between typed
  pointers counts elements.

### `struct`

```rhombus
unique_member ptr_raw
export struct Ptr(α :: type):                           // pointer.rhm
  $ptr_raw :: RawPtr
```

This defines the type constructor `Ptr` (a `specl.fun`, or a `specl.def` without
specl arguments), a `specl_bind` pattern and `specl.annot` named `Ptr`, a read
and write property per field, a `$new` (so `Ptr(α){raw}` or `.{raw}` where the
type is known), and a fallback `$assign`. The specl arguments are checked against
their patterns when the type is formed. Constraining them can cause dependency
cycles for recursive structs (`struct Node: next :: Ptr(Node)`), which is one
reason `Ptr`'s argument is a plain `α :: type`. Pointers to erased types can be
formed, converted, compared, and passed to and from Rhombus, but the operations
that depend on the element's size reject them. Dereferencing goes through
`RawPtr.load` and `RawPtr.store` (`specl α :: !Erased`,
`value :: !Erased as α`), and offsets and differences, on scalar, `Simd`,
`SparseSimd`, and `Varying` pointers, match `PtrTo(!Erased as α)`, because an
erased type's `byte_stride` is 0. Give any new operation that scales by
`α.byte_stride` the same constraint. Allocation (`PtrMut(α).alloc()`,
`SliceMut(α).alloc(n)`, ...) also requires `!Erased`, with the constraint in
the receiver pattern (`specl PtrMut(!Erased as α)`), so that an erased type
fails dispatch rather than the lazily concretized body. Library code that knows
a pointer is valid, such as a fresh allocation in `PtrMut(α).new` and
`SliceMut(α).fill_new`, stores with `prim.store` to skip the checks that
`RawPtr.store` makes under `check`; that lets `fill_new`'s loop vectorize.

**A function in a type's namespace.** `fun PtrMut.new(init)` lives in a
namespace `PtrMut` (`export namespace PtrMut` next to the struct in
`pointer.rhm`), which only binds the namespace space. `PtrMut(α).new(init)` is
still a method call on `Specl(PtrMut(α))`, and a dotted reference to a name
that the namespace doesn't have, like `Float.cast(x)` (`float.rhm` declares
`namespace Float`), falls back to a method call on the type. A new exported
namespace shows up in `pille/in_rhombus`'s exports, which `in_rhombus.rhm`
lists, so update that test.

**Dynamic allocation** (`RawPtr.alloc`, `PtrMut(α).alloc`, `PtrMut(α).new`,
`PtrMut.new`, the `RawSlice` and `SliceMut` counterparts, and `.free()` on
each) uses the C library's allocator. `RawPtr.alloc(size, align)` does the
work: `malloc` when `align` is at most `malloc_align` (twice a pointer's size)
and at most `size`, otherwise `aligned_alloc` with the alignment raised to a
pointer's size and the size rounded up to a multiple of it (macOS requires
both). An alignment that isn't a power of two (or is 0) panics under `check`
and `suppress` (pattern 3 below). Allocation failure, including an
overflowing size computation, panics under every policy, since it isn't
undefined behavior; so no allocation returns null unless its size is 0.

### Specl definitions

- `specl.def ISize: Int(RawPtr.byte_size * 8)`: a compile-time constant,
  evaluated lazily and cached per compiler. `specl.def complex.i` extends a
  namespace.
- `specl.fun name(x :: int, ...)`: a compile-time function. Parameters are
  specl patterns, cases are tried in order, `~when`, `~where`, and `~name` work.
- `specl.method (lhs :: number).$add(rhs :: number)` and
  `specl.property (Int(w)).max_value: 2**(w - 1) - 1`: compile-time methods on
  specl values. When a Pille method call's receiver and arguments are all specl
  values, the specl methods are tried first.
- `specl.annot X: ...`: an annotation predicate. A **type trait** is the triple
  in `type_traits.rhm`:

  ```rhombus
  export namespace Erased
  export specl.annot Erased:
    matching(α :: type when is_erased(α))
  export specl_bind.macro 'Erased':
    '_ :: Erased'
  ```

  The `specl_bind` macro is required, because parameter annotations are
  bindings. Without it, `x :: Erased` would bind a metavariable named `Erased`
  (see the pitfall below).

**Annotations and bindings have separate `!`, `&&`, and `||` forms**, and the
position decides which one applies. After `::` inside a pattern, or after
`is_a`, it's an annotation: `specl α :: !Erased` (`RawPtr.load`) applies the
annotation `!` to the `specl.annot`. A parameter's own `:: pat` is a binding
pattern, so `value :: !Erased as α` (`RawPtr.store`) applies the binding `!` to
the `specl_bind` macro. Either failure is a rejection, so the overload just
doesn't apply, but the messages differ: "type does not satisfy annotation" for
an annotation, "type matches negated pattern" for a `!` binding ("specialization
value ..." if the target isn't a type).

### Macros in Pille's spaces

- `expr.macro` (a Pille expression): `panic.rhm`, `cond.rhm`, the `..`
  operator in `range.rhm` (with `~order`, and a trailing `~step`; see the
  pitfall about keywords after an operand).
- `specl_bind.macro` (a pattern):
  `'(Ptr(τ) || PtrMut(τ)) where $α = τ'` (`PtrTo` in `pointer.rhm`).
- `specl_annot.macro` (an annotation) compiles to a Rhombus predicate:
  `specl_annot_meta.unpack_rhombus_predicate` gets an operand's predicate
  expression, and `pack_rhombus_predicate` wraps a new one (`!`, `&&`, and `||`
  in `kernel/specl_annot_forms.rhm`).
- `specl_expr.macro`, `labeled_expr.macro` (`loop.rhm`),
  `local_defn.macro`, and `global_defn.macro` for table-driven definitions
  (`compare_ops` and `checked_div_ops` in `int.rhm`, `generic_binops` in
  `generic_ops.rhm`).
- `operator` (`kernel/operator.rhm`) defines a Pille operator from prefix,
  infix, and postfix cases with `~order` and `~associativity`; it expands to a
  macro and `fun`s. `specl.operator` is the specl counterpart.

### `unique_member`, `priority`, `implicit`

- `unique_member add` binds `add` to an uninterned symbol `$add`, which `.$add`
  and `. $add` refer to. The defining module must be imported for `.$add` to
  resolve, so an unexported unique member is private (`$ptr_raw` in
  `pointer.rhm`, `$sparse_data` in `simd.rhm`). In macro templates `.$` is one
  token, hence `lhs.$ $name(rhs)`. The kernel declares `$call`, `$new`,
  `$assign`, `$index_read`, `$index_write`, `$coerce_to`, `$unify_with`,
  `$to_rhombus`, and `$from_rhombus`; `generic_ops.rhm` declares the operator
  methods.
- `priority p: ~lower_than q; ~higher_than r` defines a priority. Every
  priority is above `fallback`, and a definition without `~priority` gets a new
  automatic priority just above `fallback`, incomparable to every other.
- `implicit name :: pat` declares an implicit parameter, `using name` takes it
  in a method, and `using name = expr` binds it locally. Only `pille-spmd-lib`
  uses them (`program_mask`).

## Dispatch, and the errors that steer it

- Overloads for a selector are tried in priority order. **If two overloads
  match and neither has a higher priority, it's an "overload ambiguity" error**,
  not a first-match. Two methods with automatic priorities on `Int(_)` and
  `Int(32)` are ambiguous for `Int(32)`. Fix it with disjoint patterns
  (`Int(_)` / `UInt(_)` / `specl int`, as in `pointer.rhm`), a multi-case
  `fun`, or `~priority fallback` on the general one (`void.rhm`,
  `complex.rhm`, `generic_ops.rhm`).
- A pattern that fails, a false `~when`, or a failed `~where` calls
  `reject(reason)`, and dispatch moves on to the next overload. `specl.assert`
  and `specl.error` throw a `Rejection`, which ends dispatch with an error (see
  "Errors and caches" in `compiler.md`). Use patterns and
  guards to choose an overload, and asserts to reject bad input once one is
  chosen. A new `specl_bind` form likewise signals a non-match with `reject`,
  usually of a `reject.PatternMismatch("a(n) ... type", target)`. If it has
  patterns for the target's parts, build it with `specl_bind_meta.pack_destructuring`,
  not `pack_decomposition`, so that a failure in a part counts as a near miss
  (see `kernel/core_type_forms.rhm`).
- With a declared result type, a method's body is concretized only when the JIT
  links it, so an error in the body can't make dispatch fall back to another
  overload; it surfaces later. Put applicability conditions in patterns and
  guards.

## Operators and syntax that become method calls

A binary operator `lhs op rhs` first tries `lhs.$name(rhs)`; failing that, at a
lower priority, it unifies the operand types and calls
`(lhs :: γ).$name(rhs :: γ)`. So a method only needs to handle operands of the
same type.

| Operator | Method |
| --- | --- |
| `+`, `+!`, `+%` | `$add`, `$add_unchecked`, `$add_wrap` |
| infix `-`, `-!`, `-%` | `$sub`, `$sub_unchecked`, `$sub_wrap` |
| `*`, `*!`, `*%` | `$mul`, `$mul_unchecked`, `$mul_wrap` |
| `/`, `/←`, `/↓`, `/↑` (and `!` variants) | `$div`, `$div_trunc`, `$div_floor`, `$div_ceil` (`…_unchecked`) |
| `%`, `%←`, `%↓`, `%↑` (and `!` variants) | `$rem`, `$rem_trunc`, `$rem_floor`, `$rem_ceil` (`…_unchecked`) |
| `**` | `$pow` |
| `∧`, `∨`, `⊻` | `$and`, `$or`, `$xor` (bitwise; both sides evaluated) |
| `<<`, `<<%`, `<<!` (same for `>>`) | `$shl`, `$shl_wrap`, `$shl_unchecked` (`$shr…`) |
| `==`, `!=` | `$eq`, `$ne` |
| `<`, `>`, `<=`, `>=` | `$lt`, `$gt`, `$le`, `$ge` |
| prefix `-`, `-!`, `-%` | `$neg`, `$neg_unchecked`, `$neg_wrap` |
| `¬` | `$not` |
| `lhs ∈ rhs` (`in`), `∉` | `rhs.$contains(lhs)` (the receiver is the right side) |
| `lhs ⊆ rhs`, `⊄` | `rhs.$contains_all(lhs)` |

- Not methods: `!` (a specl `!` or `prim.not` on a `Boolean`), `===`/`!==`
  (`prim.repr_equivalent` after unification), and `&&`/`||` (short-circuiting,
  from `cond.rhm`).
- The `!` and `%` variants have no specl versions, so they can't be used on
  specl values.
- Other syntax: `f(x)` is `$call`; `T{a}` is `T.$new(a)`; `x[k]` is
  `$index_read`, or `$index_write` when assigned to; `x := v` is `$assign` (or
  a plain store with coercion); `x :: T` is `$coerce_to`; `for (x in c)` uses
  `$start_index`, `$end_index`, `$next_index`, `$index_read`, and `<` on the
  indexes; crossing to and from Rhombus uses `$to_rhombus` and `$from_rhombus`.
  When a step would pass a stepped range's end, its `$next_index` returns the
  end instead, so its add can't overflow (the comment in `range.rhm` gives the
  argument).
  `.{a}`, `.(a)`, and `.name` are initializer expressions (`InitExpr`), which
  coercing to a type `T` turns into `$new`, `$call`, or the property on
  `Specl(T)`.
- Generic functions like `abs(x)`, `sqrt(x)`, `floor(x)` call `x.$abs()`, etc.,
  and `mul_add(a, b, c)` calls `a.$mul_add(b, c)`, which falls back to `$mul`
  then `$add`.

## Specl in feature code

- A specl value can be any Rhombus value; types are `Type` objects from
  `pille/concretize`, interned per compiler and compared by identity.
- In a Pille expression, a name bound only in `specl_expr`, or a literal,
  becomes a constant of type `Specl(value)`, which has no run-time
  representation. That's how `ISize.cast_exact(x)` dispatches: its receiver has
  type `Specl(Int(64))`, matching `method (specl BinaryInteger as δ).cast_exact(...)`.
- `specl(e)` embeds a specl expression in Pille code; `type_of(e)` is the type
  of a Pille expression; `faux(T)` is an expression of type `T` that can't be
  lowered, for probing types:
  `'σ :: type when type_of(faux(σ) :: ($δ))'` (`CoercesTo`).
- Patterns: `Int(w)`, `UInt(_)`, `Simd(e, n)`, `Specl(n :: int)`, `p && q`,
  `p || q`, `p as id`, `p when test`, `p where pat = expr`, `!p`, `_`,
  `x :: annot`, `equal_to(e)`. Annotations: `int`, `type`, a type trait,
  `!a`, `a && b`, `a || b`, `maybe(a)`, `matching(pat)`. **A bare identifier
  that's bound in `specl_expr` is an equality pattern; an unbound one is a
  metavariable**, and repeated metavariables must match the same value.
  After `p || q`, only the metavariables that every alternative binds are
  bound, so in `(Int(w) || Simd(Int(w), n)) as α`, `n` stays unbound, and a
  later `Simd(Int(ws), n)` binds it afresh instead of matching the lane count.
- `specl.match e | pat: body | ...` picks the first matching case at compile
  time and concretizes only that body. Likewise, `if` with a specl `Boolean` test
  concretizes only the branch it takes, and `cond`, `when`, `unless`, `&&`, and
  `||` expand to `if`, so `ub.allowed || runtime_test` costs nothing under
  `allow`.

## Managed undefined behavior

`ub.checked`, `ub.suppressed`, and `ub.allowed` are specl booleans from the
current compiler's policy (`kernel/ub_policy.rhm`). `panic(msg)` has type
`Never`, which unifies with anything, so `if bad | panic("...") | value` has
`value`'s type. Under hosted execution it raises `Panic` in Rhombus, otherwise
it traps. Its message and source location are specl arguments, so tests can
match the message (`~throws "pointer difference overflow"`).

Every managed operation `$op` comes with `$op_unchecked` (the `!` operator:
undefined behavior under every policy, lowered with `nsw`, `nuw`, `exact`,
`inbounds`, and the like) and `$op_wrap` (the `%` operator: always defined) when
those make sense. The patterns in use:

1. **Split three ways**, delegating to the variants:

   ```rhombus
   method (lhs :: BinaryInteger as α).$add(rhs :: α) :: α:   // int.rhm (simplified)
     cond
     | ub.allowed: lhs +! rhs
     | ub.suppressed: lhs +% rhs
     | ub.checked:
         let res = specl.match α
         | Int(_): prim.sadd_with_overflow(lhs, rhs)
         | UInt(_): prim.uadd_with_overflow(lhs, rhs)
         when res[1] | panic("integer overflow or underflow")
         res[0]
   ```

2. **Safe or else**: `| ub.allowed || div_is_safe(lhs, rhs): lhs.$…_unchecked(rhs)
   | ub.suppressed: 0 | ub.checked: panic(...)` (`checked_div_ops` in
   `int.rhm`).
3. **Check under both `check` and `suppress`**, for memory safety:
   `unless ub.allowed || ok | panic(...)` (slice bounds in `slice.rhm`). A panic
   is a defined result under `suppress`.
4. **Check only under `check`**: `when ub.checked | check_align(raw, α.byte_align)`
   (`pointer.rhm`), `when ub.checked && stop < start | panic("inverted range")`
   and `when ub.checked && step ≤ 0 | panic("non-positive range step")`
   (`range.rhm`). Code that uses such a value must stay defined under
   `suppress` without the check: a stepped range's `∈` and `$next_index` use
   the managed `%↓` and `+`.
5. **A weaker operation under `suppress`**, e.g. an unaligned
   `prim.load(α, 1, ptr)` (`pointer.rhm`).

Factor repeated checks into plain functions (`check_align`, `check_access`,
`check_offset` in `pointer.rhm`).

## `Simd` counterparts of scalar operations

Every operation on a `Simd.Scalar` type (integers, floats, `Boolean`, raw and
typed pointers) has a lanewise counterpart on `Simd`s of that type, and a
change to one should be mirrored in the other. The exception, on purpose, is
the logical negation `!`, which takes only scalars, like `&&` and `||`: a
`Simd(Boolean, _)` is negated with `¬` (`$not`). The counterparts live in the
element type's module (`int.rhm`, `float.rhm`, `pointer.rhm`, `slice.rhm`),
next to the scalar definitions; `simd.rhm` holds the coercions and
unification rules for `Simd` types and the vector-only operations
(reductions, `iota`, `select`), and `SparseSimd`, which is being phased out.

- **Combine definitions where the body works for both**, with a pattern like
  `(BinaryInteger || Simd(BinaryInteger, _)) as α` (the arithmetic in
  `int.rhm` and `float.rhm`). Otherwise write a separate `Simd` overload right
  after the scalar one. Bodies differ mostly in their checks, which test a
  `Simd(Boolean, n)` with `.any()` or `.all()`: `(rhs in 0..w).all()`, since
  `Range.$contains` is lanewise on a `Simd`.
- An operation whose operands have two types that mustn't mix shapes (a cast's
  source and destination, a pointer and its offset) takes `Simd(_, n)` on both
  sides with the same `n`, as its own overload; see the pitfall about `||`
  under "Specl in feature code".
- **Scalars broadcast.** The generic operators unify a scalar with a `Simd`, so
  `v + 1` and `x + v` need nothing more. Where unification doesn't apply,
  there are explicit broadcasting overloads: a cast to a `Simd` type also takes
  a scalar or `Specl` source (casting it to the element type), a `Simd`
  shift takes a scalar or `Specl` amount and a scalar shifted by a `Simd`
  keeps its own type as the element type, `Simd` pointers take scalar offsets
  and a scalar pointer takes `Simd` offsets (`broadcast_offset_ops` in
  `pointer.rhm`), `Simd(Boolean, n).select` takes scalar branches, and a
  scalar typed pointer or a slice takes a `Simd` index.
- A `Specl` operand keeps its compile-time checks: `v << 8` on 8-bit lanes
  fails concretization just as the scalar shift does, because the scalar
  methods with a `specl` parameter also accept a `Simd` receiver.
- `Simd` pointers dereference with `prim.masked_gather` and
  `prim.masked_scatter` and an all-`#true` mask. A scatter stores lanes in
  order, so the highest lane wins when addresses overlap.
- Typed `Simd` pointers have no `$new`, so code rebuilds them from raw ones
  with `prim.retype(raws, ~to: φ)`, where scalar code builds the result with
  `.{...}`.
- A method head too long for one line continues with a leading `.` before the
  method name (`method (lhs :: ...)` and then `  .$shl(rhs :: ...) :: α:`), as
  the shifts in `int.rhm` do.
- Doc entries for the counterparts go in `simd.scrbl` (see `manual.md`).

## Primitives (`kernel/prim/`)

Type, index, and alignment arguments are specl expressions; values are Pille
expressions. **Primitives neither coerce nor check**: operands must already have
identical types (`binop` asserts it).

| File | Primitives |
| --- | --- |
| `binop.rhm` | `add`, `sub`, `mul` (with `_nsw`/`_nuw`), `sdiv`, `udiv` (with `_exact`), `srem`, `urem`, `shl` (with `_nsw`/`_nuw`), `lshr`, `ashr`, `and`, `or`, `xor`, `fadd` … `frem`, `pow` |
| `cast.rhm` | `prim.X(src, ~to: T)` for `sext`, `zext`, `zext_nneg`, `trunc` (and `_nsw`, `_nuw`, `_nuw_nsw`), `fpext`, `fptrunc`, `fptosi`, `fptoui` (and `_sat`), `sitofp`, `uitofp`, `inttoptr`, `ptrtoint`, `ptrtoaddr` |
| `compare.rhm` | `icmp_eq` … `icmp_uge`, `fcmp_*`; the result is `Boolean` or `Simd(Boolean, n)` |
| `overflow.rhm` | `sadd_with_overflow`, `uadd_with_overflow`, and the same for `sub` and `mul`; the result is `Tuple(T, Boolean)` |
| `mem.rhm` | `load(T, align, ptr)`, `store(align, ptr, v)`, `ptradd(ptr, off)` with `~inbounds`, `~nusw`, `~nuw` |
| `alloc.rhm` | `malloc(size)`, `aligned_alloc(align, size)`, `free(ptr)`: calls to the C library's functions (`USize` operands, `RawPtr` results), which the primitive declares in the module being lowered into (see `compiler.md`) |
| `unop.rhm` | `not`, `fneg`, `fabs`, `sqrt`, `floor`, `ceil`, `ftrunc`, `ctpop`, `bswap`, `bitreverse`, `sin`, `cos`, ... |
| `misc.rhm` | `zeroes(T)`, `constant_int(T, n)`, `constant_fp`, `poison`, `conjure`, `iota`, `unreachable`, `trap`, `retype(v, ~to: T)`, `select(c, a, b)`, `repr_equivalent`, `is_optimization_constant`, `fma` |
| `simd.rhm` | `splat`, reductions, `vp_*`, `masked_load`, `masked_store`, `masked_gather`, `masked_scatter` |
| `tuple.rhm` | `tuple_get(t, idx)`, `tuple_set(t, idx, v)` |

A new primitive builds an `Expr` with a lowering closure (see `compiler.md`);
copy the closest existing one. To call a C function, copy `alloc.rhm`'s
`c_function`, which finds or adds the declaration.

## Pitfalls

- **A misspelled or unimported name in a parameter pattern matches anything**,
  because it becomes a metavariable: `fun f(x :: Integrall)` accepts a `Double`.
  The same goes for a name that has a `specl.annot` but no `specl_bind` macro.
  After adding a pattern, test that it rejects what it should
  (`~expect_concr_fail`).
- Overlapping overloads with automatic priorities are an ambiguity error, not
  first-match (above).
- Parameter matching never coerces (above).
- `&&`/`||` short-circuit and accept specl and run-time booleans; `∧`/`∨` are
  bitwise and evaluate both sides.
- Plain `.name` selectors are global, so a method named `.len` on your type
  shares a selector with every other `.len`.
- **A keyword after an operand doesn't always stop
  `expr_meta.AfterInfixParsed` or `AfterPrefixParsed`.** They parse with the
  enforester's `stop-on-unbound` flag, but when the operand ends with an
  identifier that went through the identifier parser (in Pille, a name bound
  only in specl, such as a pattern's `w` or a `specl.def`), the enforester
  raises "the identifier is not bound as a macro, and no infix operator appears
  afterward" before it looks at the flag (`lookup-infix-implicit` in Rhombus's
  `enforest-lib/enforest/operator.rkt`). `let` names, parameters, and literals
  are fine. So a macro that takes a trailing keyword splits its tail at the
  keyword first (`split_at_keyword` in `util/syntax.rhm`), parses the operand
  from the terms before it, and checks that the parse used them all, as `..`
  does for `~step`.
- The same name is often both a specl function and a Pille function (`complex`,
  the generic functions), and `unify` is both a definition form and a specl
  function. Check which space a use is in.

## A typical feature change

Recent examples: "Add pointer differences", "Add null pointers, and check for
them under `check`", "Add wrapping and unchecked pointer arithmetic", "Add
`Erased` type trait and reject pointers to erased types" (`git log --grep`).
They touch:

1. The feature module (`private/pointer.rhm`, ...), plus any traits or patterns
   it needs (`private/type_traits.rhm`).
2. Tests: assertions in a testsuite file and/or `check`s in a plain file, with
   `~expect_concr_fail` for rejected programs and the UB-policy tests that
   `CLAUDE.md` asks for (see `testing.md`).
3. The manual: an empty `@doc(...){}` entry for each new public binding, with a
   signature that mirrors the definition, and updated signatures for changed
   ones (see `manual.md`).
4. The commit message: what each variant does under each policy, and a
   paragraph listing the prose that needs a human.
