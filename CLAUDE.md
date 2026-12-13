# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Pille extends the Rhombus language family with low-level, high-performance programming. Pille code is type-checked and specialized at compile time and then compiled to machine code through LLVM. It is a research prototype, and the Scribble docs under `pille/pille/scribblings/` are incomplete and sometimes out of date. Trust the code over the docs.

Almost everything is written in Rhombus (`.rhm`, mostly `#lang rhombus/static` or `#lang rhombus/static/and_meta`). The few `.rkt` files are either `#lang rhombus/lang_bridge` stubs that make a `.rhm` module usable as a `#lang`, or Racket code that talks to the FFI.

## Setup

Pille often depends on unreleased Racket and Rhombus changes, so use a Racket built from Git or a recent snapshot. In the ccpod container, that means the `/cracket` build described in the container instructions.

The four directories at the top level are Racket packages. Install them together:

```sh
raco pkg install pille-llvm-lib/ pille-lib/ pille-spmd-lib/ pille/
```

LLVM is not bundled. Set `PILLE_LLVM_PREFIX` to the root of an LLVM 23.1 installation that includes the LLVM shared library. `pille-llvm-lib/pille/private/llvm/llvm_c.rkt` refuses to load with any other major version. The official LLVM release builds for Linux leave out the shared library, so they don't work.

## Commands

```sh
raco setup --pkgs pille-llvm-lib pille-lib pille-spmd-lib pille   # compile everything and build the docs
raco test pille/pille/tests                                      # run all tests
raco test pille/pille/tests/range.rhm                            # run one test file
PILLE_UB_POLICY=allow raco test pille/pille/tests/collatz.rhm    # pick the undefined behavior policy
```

`PILLE_UB_POLICY` is `check` (the default), `suppress`, or `allow`. It controls how code generation handles "managed" undefined behavior such as overflow. `check` panics at run time, `suppress` makes the result defined but unspecified, and `allow` leaves it undefined.

## Tests

All tests live in `pille/pille/tests/` and need LLVM, because they JIT-compile Pille code. There are two styles.

- `#lang pille/testsuite` files (`range.rhm`, `assign.rhm`, ...) contain `test:` blocks written in Pille itself, with `assert(...)`. A test can take `~when <specl_expr>` guards, `~expect_panic`, or `~expect_concr_fail`. The module body runs every test once under each UB policy (`check`, `suppress`, `allow`), so a single failure may be reported up to three times. The implementation is in `pille-lib/pille/testsuite.rhm`.
- Plain `#lang rhombus/static` files (`collatz.rhm`, `interop.rhm`, `spmd/*.rhm`) import `pille/hosted` (with its prefix), `pille/in_rhombus open` (`pille`'s bindings in Pille's spaces), and, when they need anything else of `pille`'s, plain `pille` (also with its prefix). They define functions with `pille.fun`, call into Pille with `hosted.pille(arg :: Type, ...): body`, and compare results using Rhombus `check` forms.

Tests must never execute actual undefined behavior, i.e., anything LLVM would consider undefined behavior. Managed undefined behavior is different: under the `check` and `suppress` policies it is defined (a panic, or a defined but unspecified result), so tests may and should execute it there, to check that the management works. That means testing that it panics under `ub.checked` (`~when ub.checked` with `~expect_panic`) and that it behaves as expected under `ub.suppressed`, even where that behavior is an implementation detail. Under `allow`, managed undefined behavior is actual undefined behavior, so guard such tests with `~when` to keep them from running under that policy. Unchecked operations (`+!`, `<<!`, ...) are actual undefined behavior under every policy.

A test may create a poison value (LLVM's deferred undefined behavior), but only with a comment that carefully justifies it: say which operations produce poison, and why nothing depends on the poison values (they aren't branched on, stored, returned, passed to Rhombus, and so on). Pille doesn't document poison as part of the language, so the comment should also say that producing poison is an implementation detail the test relies on.

## Architecture

A Pille program goes through these stages, roughly one directory each in `pille-lib/pille/private/`.

1. **Kernel (`kernel/`, `kernel.rhm`).** This is the core `#lang` that `pille` is written in. It defines Pille's own syntax spaces with `space.enforest`. Expressions live in `pille_expr` (`pille/expr`). There are also `specl_expr`, `specl_bind`, `specl_annot`, `labeled_expr`, `local_defn`, `priority`, `unique_member`, and others. Macro expansion in these spaces does not produce Racket code that runs. It produces Rhombus code that, when run at compile time, builds concretized expressions. `kernel/prim/` holds the primitive operations (arithmetic, casts, memory, SIMD, and so on), which kernel-language modules reach through the `prim` namespace. `pille` itself does not export `prim`.
2. **Specialization language ("specl").** `specl_*` forms are a compile-time language for computing with types and other static values. Generic functions, overloads, `type_of`, `specl.match`, and `~when` guards are all evaluated in specl. Types such as `UInt(_)` in parameter annotations are specl patterns.
3. **Concretization (`concretize/`, re-exported by `pille/concretize`).** Concretization turns expressions into typed `Expr` objects (`Expr.Rvalue` and `Expr.Lvalue`). Each one carries its `Type` and closures that lower it to LLVM IR. Overload resolution, implicit arguments, memory layout, and type representation all happen here. Failures raise `Exn.Fail.Concretize`. Results are cached in `concretize/caches.rhm`.
4. **Lowering (`pille/lowering.rhm`).** This module provides the helpers that the lowering closures use. They include the current LLVM builder (a parameter), escapes for block terminators, and value naming.
5. **Runtime (`runtime/`).** `Compiler` turns concretized functions into LLVM modules and object code and can disassemble them using `llvm-objdump` from `PILLE_LLVM_PREFIX`. `JitLinker` links them with ORC for hosted execution. `ub_policy.rhm` reads `PILLE_UB_POLICY`.

The user-facing library is built on top of the kernel. `pille-lib/pille/main.rhm` is `#lang pille/private/kernel` and re-exports the modules in `private/` (`int.rhm`, `float.rhm`, `pointer.rhm`, `range.rhm`, `slice.rhm`, `simd.rhm`, `loop.rhm`, and so on). That's where most language features are defined, so adding a feature usually means writing kernel-level macros and specl code rather than changing the compiler.

Pille code runs in one of two modes. **Hosted execution** (`pille/hosted`) embeds Pille in a Rhombus program and JIT-compiles it with a shared global `JitLinker`. Pille can call back into Rhombus with the `rhombus` form, and `using_hosted_execution` tells code which mode it is in. **Standalone execution** is not documented yet.

The other packages:

- `pille-llvm-lib` contains hand-written Rhombus bindings to the LLVM C API, imported as `pille/llvm`. Raw FFI declarations are in `private/llvm/llvm_c.rkt`, with a Rhombus wrapper class for each LLVM concept next to it. When Pille needs an LLVM function that isn't bound yet, add it here.
- `pille-spmd-lib` implements `#lang pille/spmd` and `pille/spmd/embedded`. They provide `spmd(width):` blocks, `par_for`, and `Varying` values that are lowered to SIMD with masks.
- `pille` holds the tests and the Scribble manual. The docs use a custom set of doc forms in `scribblings/common/pille/`.

## Documentation

Don't write documentation prose. The descriptive text in the Scribble docs under `pille/pille/scribblings/` and in the README must stay human-written. That includes small fixes, such as correcting a typo or rewording a sentence that your change made inaccurate.

Any other change to the docs is fine, as long as it leaves the existing prose text as it is. For example, you can add doc entries, update an entry's signature, grammar, or documented bindings, move entries between sections or files, and refactor the doc forms in `scribblings/common/pille/`. If you remove a doc entry, because the binding it documents is gone, remove its prose along with it.

One exception applies to prose: when a binding is renamed or becomes qualified (e.g., `pille` becomes `hosted.pille`), update the references to it in prose (`@rhombus(...)`, `@rhm_expr(...)`, and so on), along with directly adjacent words that must agree with the new name, such as switching between "a" and "an". Leave the rest of the sentence as it is, and don't reflow the lines around it.

When you add a public API, also add a doc entry for it to the `.scrbl` file that covers that area. Leave the entry's body empty (`){}`, like some entries in `lang/specl.scrbl`) so a human can write the description, and don't put placeholder text there either.

When you report back, list the prose that needs a human. That means each new entry you left empty, and each place where your work makes existing prose stale or incomplete. Name each affected binding, say what changed about it (an added or removed form, a renamed operator, a new option, and so on), and point to its `.scrbl` file. Mention these in the commit message as well.

## Conventions

- Files divide top-level sections with `//====...` comment lines.
- Commit subjects are short and imperative. "Repair ..." is used for bug fixes.
