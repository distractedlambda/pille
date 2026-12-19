# Agent documentation

These notes are for coding agents working on Pille. They cover what the
human-written docs (the Scribble manual and the README) don't, and what's too
detailed for `CLAUDE.md`, which every agent reads. Read a file when your task
touches its area.

Unlike the Scribble docs and the README, these files are written and maintained
by agents, so `CLAUDE.md`'s rule against writing documentation prose doesn't
apply here.

| File | Read it when you're ... |
| --- | --- |
| [`kernel.md`](kernel.md) | adding or changing a language feature in `pille-lib/pille/private/*.rhm`: the kernel language, definition forms, overloads and methods, specl, managed undefined behavior |
| [`compiler.md`](compiler.md) | working below the language surface: `Expr` and `Type`, representations, overload resolution, lowering to LLVM IR, the `Compiler`, the JIT, and Rhombus interop |
| [`testing.md`](testing.md) | writing or running tests: the testsuite language, `hosted.pille` arguments, policies, and the JIT's overload snapshot |
| [`debugging.md`](debugging.md) | looking at generated IR and machine code, or chasing a concretization error or a panic |
| [`llvm-bindings.md`](llvm-bindings.md) | binding a new part of the LLVM C API in `pille-llvm-lib` |
| [`manual.md`](manual.md) | adding or updating entries in the Scribble manual with Pille's doc forms |

## Keeping these notes accurate

- Trust the code over these notes, as with the other docs. If you find a note
  that's wrong or stale, fix it in the same change that taught you otherwise.
- When a change of yours makes a note here inaccurate (a renamed module, a new
  definition form, a changed command), update the note in the same commit.
- Add what a future agent would otherwise have to rediscover: conventions,
  pitfalls, the steps a kind of change takes. Leave out what the code says
  plainly, and anything particular to one machine or setup.
- Refer to code by file path and identifier, not by line number, since line
  numbers drift.
