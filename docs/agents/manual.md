# Doc entries in the Scribble manual

`CLAUDE.md` says what agents may and may not change in the manual: no prose,
but entries with empty bodies, signatures, grammar, and the doc forms are fine.
This file is the how-to. The manual lives in `pille/pille/scribblings/`; its doc
forms are in `common/pille/` (`doc_forms.rhm`, `spacers.rhm`, `labels.rhm`,
`nonterminals.rhm`, `syntax.rhm`).

## Where entries go

`info.rkt` makes `pille.scrbl` the only root. It includes `lang.scrbl`,
`hosted.scrbl`, and `standalone.scrbl` (a stub). `lang.scrbl` declares
`@docmodule(~lang, pille)`, which says that every binding documented in the
`lang/` files comes from `pille`, and includes the `lang/` files;
`lang/types.scrbl` includes `lang/basic_types/`. A new `.scrbl` file is built
only if some file reaches it with `@include_section`, and it must sit under a
`@docmodule`.

| File | Documents | Implementation |
| --- | --- | --- |
| `lang/syntax.scrbl` | the nonterminals (`expr`, `body`, `specl_expr`, `specl_bind`, ...) | `kernel/expr.rhm`, `kernel/specl_*.rhm` |
| `lang/method.scrbl` | `method`, `property`, `.`, `.$`, `unique_member`, `priority`, `fallback`, shared grammar (`receiver`, `arg`, ...) | `kernel/method.rhm`, `kernel/unique_member.rhm`, `kernel/priority.rhm` |
| `lang/fun.scrbl` | `fun`, `operator` | `kernel/fun.rhm`, `kernel/operator.rhm` |
| `lang/coe.scrbl` | `coercion`, `::`, `CoercesTo`, `CoercesFrom`, `unify` | `kernel/coerce.rhm`, `kernel/unify.rhm`, `private/unify.rhm`, `private/type_traits.rhm` |
| `lang/expr.scrbl` | basic forms, the generic operators and functions, conditionals, labels and jumps, loops, iteration, `panic` | `kernel/expr_forms.rhm`, `kernel/labeled_expr_forms.rhm`, `private/generic_ops.rhm`, `private/cond.rhm`, `private/loop.rhm`, `private/iter.rhm`, `private/panic.rhm` |
| `lang/assign.scrbl` | `:=`, `$assign`, `inout`, `var` | `kernel/expr_forms.rhm`, `kernel/local_defn_forms.rhm` |
| `lang/struct.scrbl`, `lang/implicit.scrbl` | `struct`; `implicit` and `using` | `kernel/struct.rhm`, `kernel/implicit.rhm` |
| `lang/concr.scrbl` | `specl.match`, `specl.error`, `specl.assert`, `type_of`, `faux` | `kernel/cond_comp.rhm`, `kernel/expr_forms.rhm` |
| `lang/macros.scrbl` | `space.enforest` use, the `….macro` forms, the `…_meta` APIs | `kernel/*.rhm` |
| `lang/specl.scrbl` | the `specl.` definition forms, specl expressions, bindings, annotations, numeric and bitwise operations, `#%rhombus` | `kernel/specl_*.rhm`, `private/specl_ops.rhm` |
| `lang/rhombus.scrbl` | `using_hosted_execution`, `rhombus(...)`, `$to_rhombus`, `$from_rhombus` | `kernel/rhombus_interop.rhm` |
| `lang/ub.scrbl`, `lang/test.scrbl` | `ub.checked`, ...; `test:` and `assert` (under its own `@docmodule(~lang, pille/testsuite)`) | `kernel/ub_policy.rhm`; `testsuite.rkt` |
| `lang/basic_types/*.scrbl` | one file per type family: `control` (`Void`, `Never`), `specl`, `boolean`, `integer`, `float`, `complex`, `tuple`, `range`, `simd`, `pointer` (also slices, allocation, `Erased`, `alignment`, `byte_*`), `init_expr` | the matching `private/*.rhm` |
| `hosted.scrbl` | `hosted.pille`, `hosted.Panic`, `hosted.configure_jit`, `hosted.UbPolicy` | `hosted.rhm`, `in_rhombus.rhm` |

The other `basic_types` pages describe scalars only. Every operation on or with
a `Simd` goes in `simd.scrbl`, including the ones defined in the element type's
module (`Simd` shifts and casts in `int.rhm`, gathers in `pointer.rhm`, a slice
indexed by a `Simd` in `slice.rhm`), so a `Simd` counterpart of a scalar
operation doesn't make that type's page incomplete.

## Entry kinds

An entry is `@doc(signature ...){prose}`. Several signatures in one `@doc`
share a box. An agent-written entry has an empty body, written exactly `){}` on
the closing line:

```scribble
@doc(
  method (ptr :: RawPtr).$sub(other :: RawPtr) :: ISize

  method (ptr :: RawPtr).$sub_unchecked(other :: RawPtr) :: ISize

  method (ptr :: RawPtr).$sub_wrap(other :: RawPtr) :: ISize
){}
```

Write the signature to mirror the definition in the code: same parameter
patterns, same result type. The forms that `doc_forms.rhm` provides, and the
space each documents a name in:

| Form | Example | Name defined in |
| --- | --- | --- |
| `expr.macro '...'` | `expr.macro 'panic($msg)'` | `pille/expr` (the first literal token) |
| `specl_expr.macro`, `specl_bind.macro`, `specl_annot.macro` | `specl_bind.macro '! $specl_bind'` | the matching `pille/specl_…` space |
| `global_defn.macro`, `labeled_expr.macro`, `local_defn.macro` | `global_defn.macro 'specl.def $id_name $maybe_annot = $specl_expr'` | `rhombus/defn`, `pille/labeled_expr`, `pille/local_defn` |
| `type Name`, `type Name(args)` | `type Ptr(α :: type)` | `pille/specl_expr`, plus link targets in `specl_bind` and `specl_annot` |
| `struct Name(args): field :: T ...` | | `pille/specl_expr` and `pille/specl_bind` |
| `specl.def`, `specl.fun`, `specl.operator` | `specl.fun BinaryInteger.Containing(x :: int, y :: int) :: BinaryInteger` | `pille/specl_expr` |
| `fun`, `operator` | `operator (lhs :: α) + (rhs :: β): ~transparent ~order: addition` | `pille/expr` |
| `unique_member id`, `priority id` | `unique_member add` | `pille/unique_member`, `pille/priority` |
| `method`, `property`, `coercion`, `unify`, `specl.method`, `specl.property` | `property (inout ptr :: PtrTo(α)).raw := (new_raw :: RawPtr)` | nothing (see below) |

Rhombus's own `doc` features work too: `grammar name | alt | ...` (`ε` for an
empty alternative), `operator_order: ~order: ...`, `non_target: ...` (to show a
binding documented elsewhere without defining it again), `~nonterminal`,
`~nonterminal_key`, and `~meta`.

### Metavariables and linking inside signatures

- In quoted macro patterns, `$x` is a metavariable. Names of global nonterminals
  (`nonterminals.rhm`: `$body`, `$expr`, `$id`, `$receiver`, `$specl_bind`,
  ...) link to their grammar automatically, so choose metavariable names with
  that in mind. A file can add its own with `@(nonterminal: ...)`.
- In signature-style entries (`method`, `fun`, `type`, ...), an identifier that
  starts with a lowercase letter, possibly after underscores, is a
  metavariable; that includes Greek letters like `α` and `φ`. Capitalized names,
  and anything after `::`, are literal and link. Prose then refers to a
  metavariable as plain `@rhombus(ptr)`.
- A literal token links in the entry's own space. A token from another space
  needs an escape, e.g. `#,(pille_specl_expr(=))` or `#,(pille_expr(::))`.

## References in prose

Prose stays human-written, but you may update references when a binding is
renamed (see `CLAUDE.md`), and you may need to write them in grammar or
signatures. The shorthands, from `scribblings/common.rhm`:

- `pille_expr(...)` (looks in `pille/expr`, then `pille/specl_expr`),
  `pille_specl_expr`, `pille_specl_bind`, `pille_specl_annot`,
  `pille_local_defn`, `pille_labeled_expr`, `pille_unique_member`,
  `pille_priority`, `pille_global_defn`.
- `rhm_expr`, `rhm_annot`, `rhm_defn`, `rhm_decl`, `rhm_space` for Rhombus.
  Rhombus is imported for label only with the prefix `rhm`, so in `lang/` it's
  `@rhm_expr(rhm.List)`.
- Plain `@rhombus(...)` looks in the Rhombus expression space: it links Pille's
  definition forms (`@rhombus(method)`) but not types (`@rhombus(RawPtr)`
  doesn't link; `@pille_specl_expr(RawPtr)` does). Traits that exist only as
  annotations, like `Erased`, need `@pille_specl_annot`.

Two files differ: `macros.scrbl` leaves out Pille's `fun`, `operator`, and `::`
doc forms, so `fun` there is Rhombus's; and `hosted.scrbl` imports Pille's doc
forms with the prefix `pille`, so plain `expr.macro`, `fun`, and `class` there
are Rhombus's and Pille's are `pille.fun`, `pille.specl_bind`, and so on.

## Building and checking

```sh
raco setup --pkgs pille-llvm-lib pille-lib pille-spmd-lib pille
```

This compiles and renders the manual (into Racket's documentation directory for
the installation scope the packages are installed in). With up-to-date code, the
docs take about half a minute to rebuild from scratch. It currently builds
without warnings, so treat any new warning as yours. To render into a scratch
directory instead, without touching the installation:

```sh
raco scribble --htmls --dest <dir> ++xref-in setup/xref load-collections-xref \
  pille/pille/scribblings/pille.scrbl
```

What the build catches and what it doesn't:

- **An entry that names a binding the code doesn't export fails the build**
  ("identifier to document has no for-label binding in space ..."). That catches
  stale entries, and a new `unique_member` that the code never exports.
- **Entries that define no name (`method`, `property`, `coercion`, `unify`,
  `specl.method`, `specl.property`) are never checked.** A made-up method
  signature renders fine, so compare it with the code yourself.
- **A reference to the wrong space, or to a binding without a label, silently
  renders as plain text.** Only broken `@tech` and `@secref` references warn
  ("undefined tag"). To check a link, look for the anchor in the rendered HTML,
  e.g. `(def._((lib._pille/main..rkt)._.Raw.Ptr._pille/specl_expr))` (capitals
  get a `.` prefix, `$` becomes `~24`).
- Documenting a binding twice warns ("collected information for key multiple
  times"); use `non_target:` for a second appearance.
- A box outside any `@docmodule` warns "no declared exporting libraries for
  definition".
- `@nontermref` to an unknown nonterminal is an error.

## Labels

`common/pille/labels.rhm` imports `pille` for label (phase 0 in full, phase 1
without the `decl` and `defn` spaces, since `pille` exports different bindings at
the two phases) and Rhombus as `rhm`. Anything else needs a `meta_label` import
in the file that uses it, as `pointer.scrbl` does for `Nat` and `ptr_t`, and
`expr.scrbl` and `rhombus.scrbl` do for `pille/hosted`.

## Changing the doc forms

- Each form is a `doc.bridge` (what the entry defines and in which space) plus,
  for signature-style forms, a `spacer.bridge` (which space each part of the
  signature links in). A new form needs both, or its signature links in the
  wrong places.
- The `specl.` forms are exported through `export namespace specl`; top-level
  forms need their own `export`.
- `spacers.rhm` already has spacers for `::`, `specl`, `type_of`, `equal_to`,
  `.$`, and `$`.

## In the commit message and report

List each empty entry you added and each piece of prose your change made stale,
naming the binding, what changed, and the `.scrbl` file, as `CLAUDE.md`
requires. Recent commits put this under a "Prose there that needs a human:"
list, e.g. "- `PtrTo`: no longer matches pointers to erased types."
