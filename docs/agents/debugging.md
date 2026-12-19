# Debugging Pille code and the compiler

## Seeing the generated code

`Compiler` logs to the Racket logger topic `pille_codegen` at the `debug`
level. Turn it on with `PLTSTDERR`:

```sh
PLTSTDERR="error debug@pille_codegen" racket pille/pille/tests/collatz.rhm
```

(`error` keeps the default for every other topic.) Three kinds of messages
appear, all in `compiler.rhm`:

- `defining "<name>"` when `Compiler.define_function` is called, i.e. when a
  call to a new specialization is first concretized. If the function declares
  its result type, its body isn't concretized yet.
- `lowered "<name>"`, followed by that one function's unoptimized LLVM IR, once
  its body has been concretized and lowered.
- `incrementally compiled "<name>"`, followed by the optimized IR (after
  `default<O3>`, with its callees linked in as `available_externally` so they
  can be inlined) and the machine code, disassembled with
  `$PILLE_LLVM_PREFIX/bin/llvm-objdump`. Look here to check what a feature
  actually compiles to.

Names are readable forms of the native symbols. Internally every function is
named `pille.<n>` (`Compiler.gen_native_symbol`); the log maps those back to
`<display name>#<k>`, such as `collatz_ssa.$call(UInt(64))#0` (function
`collatz_ssa` called with a `UInt(64)`), `UInt(64).$add(UInt(64))#0` (the `+`
method), or `pille#0` (the entry stub of a `hosted.pille` form). Calls to
`Specl(3)$coerce_to(Specl(UInt(64)))` in unoptimized IR are literal
coercions, which optimization folds away.

In a testsuite file every test runs three times (once per UB policy), so expect
the log three times over. To study one function, copy it into a small plain
Rhombus module (see `testing.md`) and run that with `racket`.

## Concretization errors

Concretization failures are `Exn.Fail.Concretize` (from `pille/concretize`,
defined in `concretize/exn.rhm`). The common messages:

- "no applicable overload", with the receiver type, selector, and argument
  types. The selector is the method name, e.g. `#'not_a_method` or `#'$add`
  for `+`. If some overload was tried and failed for a reason other than not
  applying, its error appears as a "caused by:" clause.
- "overload ambiguity": two overloads match and neither has priority over the
  other (see `kernel.md` on priorities).
- "dependency cycle during concretization": a cached computation needed its
  own result. The usual cause is a recursive function or method without a
  declared result type, whose body must be concretized to learn the type it
  returns (see `compiler.md`). Constraints on a struct's specl arguments can
  cause one too, for structs that refer to themselves.
- Annotation failures from specl, such as "target does not satisfy annotation".

These errors often **don't point at the failing code**: dispatch for a method
call doesn't pass a source location, so the message and its `srclocs` can be
empty of user locations, and the context lines show only compiler internals.
The body of a function or method with a declared result type is also
concretized lazily: when the JIT links it, not where it's called. So its error
surfaces from the `hosted.pille` call (or test) that first needed the function,
and a body nobody calls is never checked at all. To find the culprit, turn on
the `pille_codegen` log: the failing function is usually one that has a
`defining` line but no `lowered` line.

Once a lazily concretized function has failed, it stays failed for the life of
that JIT linker (the error is cached). In a plain test file, call
`hosted.configure_jit()` to start over; the testsuite does this by itself.

## Panics

A panic in hosted code raises `hosted.Panic` (an `Exn.Fail` subclass) in
Rhombus. Its source location is where `panic` was called, which for managed
undefined behavior is inside the library (e.g. `private/int.rhm` for "integer
overflow or underflow"), not the user's operation. In standalone code
(`using_hosted_execution` is false), `panic` compiles to a trap instead.

## Stale compiled code

If behavior doesn't match the source, or errors mention missing or mismatched
bindings, rebuild: `raco setup --pkgs pille-llvm-lib pille-lib pille-spmd-lib
pille`. `raco test` and `racket` don't recompile dependencies on their own (see
`testing.md`).
