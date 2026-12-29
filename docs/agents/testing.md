# Writing and running tests

`CLAUDE.md` describes the two test styles and the rules about undefined behavior
and poison. This file covers the mechanics behind them. The testsuite language
is implemented in `pille-lib/pille/testsuite.rkt` (`testsuite.rhm` is only its
`lang_bridge` stub), and the `hosted.pille` form in `pille-lib/pille/hosted.rhm`.

## Running tests

```sh
raco test -j 8 pille/pille/tests                # whole suite, 8 files at a time
raco test pille/pille/tests/pointer_hosted.rhm  # one file
racket pille/pille/tests/pointer_hosted.rhm     # same tests, no summary line
```

- **Compile before testing.** `raco test` doesn't update `compiled/` files
  (unless you pass `-y`). After you edit a module in `pille-lib`,
  `pille-llvm-lib`, or `pille-spmd-lib`, run
  `raco setup --pkgs pille-llvm-lib pille-lib pille-spmd-lib pille` (or
  `raco make -v <test file>`) first. Otherwise Racket recompiles the edited
  module in memory on every run, while the modules that depend on it load their
  old compiled code.
- Tests run in the module body, so `racket <file>` runs them too. That's
  handy together with `PLTSTDERR` (see `debugging.md`).
- **Pass `--configure-runtime` when naming several files.** Given more than one
  path, `raco test` doesn't configure each file's language, so error messages
  print values as Racket does (`(IntType ... 32)`, not `Int(32)`), and tests of
  messages fail (`rejection.rhm`). One file or one directory is fine without it.
- `raco test` counts each `test:` in a testsuite file once per UB policy, so
  the total is three times the number of `test:` blocks there.

## `#lang pille/testsuite`

A testsuite module is a `#lang pille` module plus two forms: `test:` and
`assert`. Its body can hold any Pille definitions (`fun`, `struct`, `method`,
`specl.def`, macros, ...) alongside `test:` blocks. The module collects the
tests and runs them all at the end of the module body, so every definition is
visible to every test, wherever it appears in the file.

```rhombus
test:
  ~when ub.checked
  ~expect_panic
  let a :: Int(8) = 127
  a + (1 :: Int(8))
```

- Options come before the body:
  - `~when expr` or `~when: expr; ...`. A test can have several; all of them
    must hold. Guards are specl expressions, evaluated once per policy with the
    JIT's `Compiler` current, so `ub.checked`, `ub.suppressed`, `ub.allowed`,
    `using_hosted_execution`, and comparisons like `RawPtr.byte_size == 8` all
    work.
  - `~expect_panic`: the body must panic.
  - `~expect_concr_fail`: the body must fail concretization
    (`Rejection`, from `pille/concretize`), e.g. a type error. It can't be combined with
    `~expect_panic`.
- The body is Pille code, compiled as `hosted.pille: body`. Its value is
  discarded; the test passes if the body finishes (or panics, or fails
  concretization, as expected).
- `assert(e)` panics with `"assertion failed"` and the `assert`'s source
  location.
- A failure is printed as `<file>:<line>:<col>[ub_policy=<policy>]: <remark>:
  <message>`, where the remark is one of "test panicked", "test failed
  concretization", "test was expected to panic, but did not", "test was
  expected to fail concretization, but did not", "error evaluating test guards",
  or "test failed in an unexpected manner". After a guard error or an unexpected
  exception, the runner replaces the JIT linker, so later tests start fresh.
- `PILLE_UB_POLICY` has no effect here: `run_tests` calls
  `hosted.configure_jit(~ub_policy: ...)` for each of `check`, `suppress`, and
  `allow` in turn.
- A testsuite can `import:` Pille libraries, e.g. `pille/spmd/embedded open`
  in `spmd/basics.rhm`.
- A testsuite can't look at a panic's message, at why concretization failed
  (`~expect_concr_fail` passes on any failure, a typo included), or at values
  on the Rhombus side. Use a plain Rhombus test file for that. A feature tested
  both ways gets a pair of files: `alloc.rhm`, `pointer.rhm`, `range.rhm`, and
  `simd.rhm` are testsuites, and `alloc_hosted.rhm`, `pointer_hosted.rhm`,
  `range_hosted.rhm`, and `simd_hosted.rhm` hold the checks that need Rhombus.
- A testsuite also can't see a `Simd`'s lanes except through reductions and
  comparisons. A `Simd` crosses to Rhombus as a list, both as a
  `hosted.pille` argument (`v :: Simd(UInt(8), 4) = [1, 2, 3, 4]`) and as a
  result, so `simd_hosted.rhm` checks lanewise results with `~is [...]`.

## Plain Rhombus test files

These are `#lang rhombus/static` (or `rhombus/static/and_meta`) modules. They
define Pille code with the `pille`-prefixed definition forms (`pille.fun`,
`pille.struct`, `pille.method`, ...) and run it with `hosted.pille`:

```rhombus
check:
  let buf = make_buffer(4)
  hosted.pille(p :: Ptr(UInt(32)) = buf):
    [p[], p[0], p[3]]
  ~is [0, 0, 30]
```

`hosted.pille`'s optional argument list takes these forms (examples from
`interop.rhm`):

| Form | Meaning |
| --- | --- |
| `x :: Int(32) = rhm_expr` | a run-time argument of that Pille type, initialized from a Rhombus expression |
| `x :: Int(32)` | the same, initialized from the Rhombus variable `x` |
| `specl x` | the Rhombus value of `x`, passed as a specialization-time argument |
| `specl (n :: nat) = rhm_expr` | a specl argument matched against a specl binding |
| `specl.let w = 4` | a specl binding local to the body, usable in later arguments' types |

Each `hosted.pille` site compiles one specialization per distinct list of
`specl` argument values and caches it in the current JIT linker. The body's
value is converted back to Rhombus. Returning a type that can't cross to Rhombus
raises "Rhombus interop unsupported".

- Compare results with `check: ... ~is value`. A panic is a `hosted.Panic`
  (which extends `Exn.Fail`), so `~throws "message"` checks a panic's message,
  just as it checks a concretization error's (`~throws "no applicable
  overload"`). `~throws` looks for its string anywhere in the message, and a
  "no applicable overload" error lists the candidates and why each didn't apply,
  so a test can match one of those reasons instead (`~throws "type matches
  negated pattern"` in `pointer_hosted.rhm`). `rejection.rhm` tests the messages
  themselves: which candidates are listed, and where errors point.
- **The JIT sees only overloads defined before it was created.** A `Compiler`
  snapshots the global overload tables when it's constructed, and the global
  JIT linker is created by the first `hosted.pille` call (or by
  `hosted.configure_jit`). A `pille.fun` or `pille.method` defined after that
  is invisible to the JIT until the next `hosted.configure_jit(...)`, and calls
  to it fail with "no applicable overload". Put definitions before the first
  `hosted.pille`, or call `hosted.configure_jit` after them (`jit_control.rhm`
  tests this, and `pointer_hosted.rhm` relies on it).
- **Syntax errors** happen while a module is expanded, so a plain file
  checks them by declaring a fresh module with `eval`, under a fresh
  `Evaluator.make_rhombus()`, and `~throws` (`declare` in `priority.rhm` and
  `range_hosted.rhm`).
- Plain files use `PILLE_UB_POLICY` unless they pick a policy themselves.
  To cover several policies in one file, call
  `hosted.configure_jit(~ub_policy: #'suppress)` (etc.) before each section,
  as `pointer_hosted.rhm` does, or put the `check`s in a `for` loop over the
  policies, as `alloc_hosted.rhm` does. `hosted.configure_jit()` with no
  argument goes back to the policy from the environment.

## Testing allocation

LLVM may elide an allocation whose pointer doesn't escape, and fold the
allocation's null check as if it had succeeded: a testsuite test that
allocates an impossible size and frees it doesn't panic. So test the allocator
failing (and the panic that follows) where the pointer escapes, as
`alloc_hosted.rhm` does by returning it to Rhombus. In a testsuite, test only
failures that happen before the allocator is called (an overflowing size, a
bad alignment), as `alloc.rhm` does. A testsuite checks alignment with
`USize.cast_wrap(ptr -% RawPtr.null) % align == 0`.

A testsuite gets memory to work on by allocating it, as `make_buffer` in
`pointer.rhm` does; tests needn't free it. Memory from `alloc` is
uninitialized, so store to it before loading, or allocate with `SliceMut.new`
or `PtrMut.new`, which take an initial value. A test moved from a plain file
that ran under one policy (with memory from Rhombus's `ffi`) runs under all
three in a testsuite, so guard anything that's managed undefined behavior under
`allow`: a misaligned access, a `+` that leaves its allocation (an `inbounds`
GEP there, and LLVM knows an allocation's size), a typed difference that isn't
a whole number of elements, and so on.

## What to cover in a new feature's tests

Look at the tests for the most similar existing feature first (e.g.
`integer.rhm` for arithmetic, `pointer.rhm` and `pointer_hosted.rhm` for
memory). Recent features were tested with:

- the plain behavior, as `assert`s in a testsuite or `check ... ~is` in a plain
  file;
- `~expect_concr_fail` tests for programs that must be rejected (wrong types,
  unsupported element types, ...);
- for managed undefined behavior, a `~when ub.checked` + `~expect_panic` test
  and a `~when ub.suppressed` test, as `CLAUDE.md` requires (in a plain file,
  `~throws "<panic message>"` sections under each policy);
- values that cross to Rhombus (arguments and results), when the feature adds a
  type.
