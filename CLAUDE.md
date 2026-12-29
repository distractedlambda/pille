# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Pille extends the Rhombus language family with low-level, high-performance programming. Pille code is type-checked and specialized at compile time and then compiled to machine code through LLVM. It is a research prototype, and the Scribble docs under `pille/pille/scribblings/` are incomplete and sometimes out of date. Trust the code over the docs.

Almost everything is written in Rhombus (`.rhm`, mostly `#lang rhombus/static` or `#lang rhombus/static/and_meta`). The exceptions are `.rkt` files of three kinds:

- Modules that also serve as a `#lang` (`pille`, `pille/private/kernel`, `pille/testsuite`, `pille/spmd`). They're written in Rhombus but live in `main.rkt`, `kernel.rkt`, `testsuite.rkt`, and `spmd.rkt`, each with a `reader` submodule, so that `#lang` can find them. Next to each is a `.rhm` file of the same name that's only a `#lang rhombus/lang_bridge` stub, which makes the `.rkt` module importable from Rhombus. Edit the `.rkt` file, not the stub.
- Racket code that reaches below Rhombus: the LLVM FFI (`pille-llvm-lib/pille/private/llvm/llvm_c.rkt`), Chez Scheme primitives for locking objects in memory (`pille-lib/pille/private/util/ptr-internals.rkt`), and reading a namespace's members from Rhombus's representation of it (`pille-lib/pille/private/namespace_members.rkt`).
- `info.rkt` package metadata.

## Setup

Pille often depends on unreleased Racket and Rhombus changes, so use a Racket built from Git or a recent snapshot.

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

`PILLE_UB_POLICY` is `check` (the default), `suppress`, or `allow`. It controls how code generation handles "managed" undefined behavior such as overflow. `check` panics at run time, `suppress` makes the result defined but unspecified, and `allow` leaves it undefined. It only sets the default: `#lang pille/testsuite` files run every test under all three policies regardless, and `hosted.configure_jit(~ub_policy: ...)` overrides it.

`raco test` doesn't recompile anything. After editing a module in one of the libraries, rerun `raco setup` (above) before testing.

## Tests

All tests live in `pille/pille/tests/` and need LLVM, because they JIT-compile Pille code. There are two styles.

- `#lang pille/testsuite` files (`range.rhm`, `assign.rhm`, ...) contain `test:` blocks written in Pille itself, with `assert(...)`. A test can take `~when <specl_expr>` guards, `~expect_panic`, or `~expect_concr_fail`. The module body runs every test once under each UB policy (`check`, `suppress`, `allow`), so a single failure may be reported up to three times. The implementation is in `pille-lib/pille/testsuite.rkt`.
- Plain `#lang rhombus/static` files (`collatz.rhm`, `interop.rhm`, `spmd/collatz.rhm`) import `pille/hosted` (with its prefix), `pille/in_rhombus open` (`pille`'s bindings in Pille's spaces), and, when they need anything else of `pille`'s, plain `pille` (also with its prefix). They define functions with `pille.fun`, call into Pille with `hosted.pille(arg :: Type, ...): body`, and compare results using Rhombus `check` forms.

Tests must never execute actual undefined behavior, i.e., anything LLVM would consider undefined behavior. Managed undefined behavior is different: under the `check` and `suppress` policies it is defined (a panic, or a defined but unspecified result), so tests may and should execute it there, to check that the management works. That means testing that it panics under `ub.checked` (`~when ub.checked` with `~expect_panic`) and that it behaves as expected under `ub.suppressed`, even where that behavior is an implementation detail. Under `allow`, managed undefined behavior is actual undefined behavior, so guard such tests with `~when` to keep them from running under that policy. Unchecked operations (`+!`, `<<!`, ...) are actual undefined behavior under every policy.

A test may create a poison value (LLVM's deferred undefined behavior), but only with a comment that carefully justifies it: say which operations produce poison, and why nothing depends on the poison values (they aren't branched on, stored, returned, passed to Rhombus, and so on). Pille doesn't document poison as part of the language, so the comment should also say that producing poison is an implementation detail the test relies on.

## Architecture

A Pille program goes through these stages, roughly one directory each in `pille-lib/pille/private/`.

1. **Kernel (`kernel/`, `kernel.rkt`).** This is the core `#lang` that `pille` is written in. It defines Pille's own syntax spaces. Expressions live in `pille_expr` (`pille/expr`), and `specl_expr`, `specl_bind`, and `specl_annot` are the other spaces defined with `space.enforest`. `labeled_expr`, `label`, `local_defn`, `implicit`, `priority`, and `unique_member` are defined with `space.transform`. In the kernel language, `expr`, `fun`, and `operator` are Pille's, and Rhombus's expression forms aren't bound outside `meta` (see `docs/agents/kernel.md`). Macro expansion in these spaces does not produce Racket code that runs. It produces Rhombus code that, when run at compile time, builds concretized expressions. `kernel/prim/` holds the primitive operations (arithmetic, casts, memory, SIMD, and so on), which kernel-language modules reach through the `prim` namespace. `pille` itself does not export `prim`.
2. **Specialization language ("specl").** `specl_*` forms are a compile-time language for computing with types and other static values. Generic functions, overloads, `type_of`, `specl.match`, and `~when` guards are all evaluated in specl. Types such as `UInt(_)` in parameter annotations are specl patterns.
3. **Concretization (`concretize/`, re-exported by `pille/concretize`).** Concretization turns expressions into typed `Expr` objects (`Expr.Rvalue` and `Expr.Lvalue`). Each one carries its `Type` and closures that lower it to LLVM IR. Overload resolution, implicit arguments, memory layout, and type representation all happen here, though the concrete `Type` subclasses are defined in `kernel/core_types.rhm` and `kernel/struct.rhm`. A failure that something else may recover from calls `reject` with a structured reason (`concretize/rejection.rhm`), and any other failure throws a `Rejection` exception right away. Results are cached with the helpers in `concretize/caches.rhm`.
4. **Lowering (`pille/lowering.rhm`).** This module provides the helpers that the lowering closures use. They include the current LLVM builder (`lowering.builder()`, set by `with_builder`), escapes for block terminators, value naming, packing of multiple values into one LLVM value, and `create_internal_function`, which defines an LLVM function for a concretized body and returns a closure that lowers calls to it.
5. **Runtime (`runtime/`).** `Compiler` turns concretized functions into LLVM modules and object code. Its debug log (logger topic `pille_codegen`) shows the IR and, disassembled with `llvm-objdump` from `PILLE_LLVM_PREFIX`, the machine code. `JitLinker` links them with ORC for hosted execution, and `global_jit.rhm` holds the shared linker. `ub_policy.rhm` reads `PILLE_UB_POLICY`.

The user-facing library is built on top of the kernel. `pille-lib/pille/main.rkt` is `#lang pille/private/kernel` and re-exports the modules in `private/` (`int.rhm`, `float.rhm`, `pointer.rhm`, `range.rhm`, `slice.rhm`, `simd.rhm`, `loop.rhm`, and so on). That's where most language features are defined, so adding a feature usually means writing kernel-level macros and specl code rather than changing the compiler.

Pille code runs in one of two modes. **Hosted execution** (`pille/hosted`) embeds Pille in a Rhombus program and JIT-compiles it with a shared global `JitLinker`. Pille can call back into Rhombus with the `rhombus` form, and `using_hosted_execution` tells code which mode it is in. **Standalone execution** is not documented, and there's no driver for it yet: only `global_jit.rhm` creates a `Compiler`, always for hosted execution. Code still anticipates it, e.g. `panic` traps when `using_hosted_execution` is false.

The other packages:

- `pille-llvm-lib` contains hand-written Rhombus bindings to the LLVM C API, imported as `pille/llvm`. Raw FFI declarations are in `private/llvm/llvm_c.rkt`, with a Rhombus wrapper (a veneer over the raw pointer) for each LLVM concept next to it. When Pille needs an LLVM function that isn't bound yet, add it here.
- `pille-spmd-lib` implements `#lang pille/spmd` and `pille/spmd/embedded`, written in `#lang pille` rather than the kernel language. They provide `spmd(width):` blocks, `par_for`, and `Varying` values that are lowered to SIMD with masks.
- `pille` holds the tests and the Scribble manual. The docs use a custom set of doc forms in `scribblings/common/pille/`.

## Documentation

Don't write documentation prose. The descriptive text in the Scribble docs under `pille/pille/scribblings/` and in the README must stay human-written. That includes small fixes, such as correcting a typo or rewording a sentence that your change made inaccurate.

Any other change to the docs is fine, as long as it leaves the existing prose text as it is. For example, you can add doc entries, update an entry's signature, grammar, or documented bindings, move entries between sections or files, and refactor the doc forms in `scribblings/common/pille/`. If you remove a doc entry, because the binding it documents is gone, remove its prose along with it.

One exception applies to prose: when a binding is renamed or becomes qualified (e.g., `pille` becomes `hosted.pille`), update the references to it in prose (`@rhombus(...)`, `@rhm_expr(...)`, and so on), along with directly adjacent words that must agree with the new name, such as switching between "a" and "an". Leave the rest of the sentence as it is, and don't reflow the lines around it.

When you add a public API, also add a doc entry for it to the `.scrbl` file that covers that area. Leave the entry's body empty (`){}`, like some entries in `lang/specl.scrbl`) so a human can write the description, and don't put placeholder text there either.

When you report back, list the prose that needs a human. That means each new entry you left empty, and each place where your work makes existing prose stale or incomplete. Name each affected binding, say what changed about it (an added or removed form, a renamed operator, a new option, and so on), and point to its `.scrbl` file. Mention these in the commit message as well.

## Agent docs

`docs/agents/` holds documentation for agents that's too detailed for this file and isn't covered by the human-written docs. Agents write and maintain it, so the rule against writing documentation prose doesn't apply there. `docs/agents/README.md` lists the files and says when to read each: `kernel.md` for language features, `compiler.md` for concretization, lowering, and the runtime, `testing.md`, `debugging.md`, `llvm-bindings.md`, and `manual.md` for doc entries.

**Keep these docs up to date as part of every change.** Before you commit, check whether your change affects anything they describe, such as a module's location, a definition form, a command, a convention, or a pitfall. If it does, update the notes in the same commit. Also add a note when you had to work out something that a future agent would otherwise have to rediscover, and fix any note you find to be wrong, even if your change didn't cause the error. The same applies to this file.

## Conventions

- Files divide top-level sections with `//====...` comment lines.
- In specl patterns, name what a pattern matched with `pat as id` (`!Erased as α`, `PtrTo(_) as φ`), not `id && pat` (`α && !Erased`, `φ && PtrTo(_)`). The latter is an older style that's being phased out: don't write it in new code, and prefer `as` in patterns you're changing anyway.
- Commit subjects are short and imperative. "Repair ..." is used for bug fixes.
