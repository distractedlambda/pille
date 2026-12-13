#lang rhombus/scribble/manual

@(import:
    "common.rhm" open
    "common/pille/doc_forms.rhm" as pille
    "common/pille/spacers.rhm" as ~none:
      expose:
        $
    only_meta 0:
      meta_label:
        ffi open
        pille
        pille/hosted
        pille/in_rhombus open
        rhombus/and_meta open
        rhombus/delay open)

@(nonterminal:
    expr: block
    id: block
    maybe_specl_annot: pille.specl.def maybe_annot ~defn
    pille_body: pille.expr body ~space
    specl_bind: pille.specl_bind ~space
    specl_expr: pille.specl_expr ~space)

@title{Hosted Execution}

@docmodule(pille/hosted)
@docmodule(~open, ~no_declare, pille/in_rhombus)

@margin_note{
The @rhombusmodname(pille/in_rhombus) module plays some
tricks with namespaces to achieve its filtered exports and
to avoid name collisions with Rhombus. The primary
consequence is that the namespaces exported from
@rhombusmodname(pille/in_rhombus) are not always the same as
the corresponding exports from @rhombuslangname(pille), so
extensions to @rhombusmodname(pille/in_rhombus)'s namespaces
may not resolve as expected if they are imported back into a
@rhombuslangname(pille) module.}

@deftech{Hosted execution} embeds Pille code within a
Rhombus host program, backed by a simple JIT compiler. The
@rhombusmodname(pille/hosted) module provides bindings for
entering and configuring hosted execution, while
@rhombusmodname(pille/in_rhombus) re-exports only the
bindings of @rhombuslangname(pille) which are in
Pille-specific binding spaces, including those nested within
namespaces (making it safe to @rhombus(open, ~impo) within
@rhombuslangname(rhombus) modules).

@section{Calling Pille From Rhombus}

@doc(
  expr.macro 'hosted.pille:
                $pille_body'

  expr.macro 'hosted.pille($capture, ...):
                $pille_body'

  grammar capture
  | $dyn_capture
  | $specl_capture
  | $specl_let

  grammar specl_capture
  | #,(pille_expr(specl)) $specl_bind #,(rhm_expr(=)) $expr
  | #,(pille_expr(specl)) $id

  grammar dyn_capture
  | $id #,(pille_expr(::)) $specl_expr #,(rhm_expr(=)) $expr
  | $id #,(pille_expr(::)) $specl_expr

  grammar specl_let
  | #,(pille_local_defn(specl.let)) $specl_bind $maybe_specl_annot #,(pille_specl_expr(=)) $specl_expr
  | #,(pille_local_defn(specl.let)) $specl_bind $maybe_specl_annot:
      $specl_expr
){
  Executes the @rhombus(pille_body) as a Rhombus expression,
  possibly with @rhombus(capture)s that pass values from
  Rhombus into Pille. A @rhombus(specl_capture) passes a
  Rhombus value into Pille as a specialization value, while
  a @rhombus(dyn_capture) passes a Rhombus value into Pille
  as an ordinary runtime value; in the latter case, a Pille
  type must be specified, and that type must be
  @tech{interoperable}. In any case, the result of the
  @rhombus(pille_body) must be of an interoperable type, and
  it becomes the result of the @rhombus(hosted.pille) expression.

  A @rhombus(specl_let) does not actually capture additional
  values from Rhombus, but can establish additional
  specialization-language bindings that are used by
  subsequent @rhombus(capture)s (and by the
  @rhombus(pille_body)).

  The compilation of the @rhombus(pille_body) (including
  concretization) is deferred until the first time the
  @rhombus(hosted.pille) expression is executed; moreover, each
  unique combination of @rhombus(specl_capture) values
  results in a unique compilation. All such compilations are
  cached at module scope, regardless of where the
  @rhombus(hosted.pille) expression occurs.

  From the perspective of Rhombus, execution of the
  @rhombus(pille_body) occurs within a
  @rhombus(~collect_safe) @rhm_ffi_tech{foreign callout};
  this means that Pille execution does not prevent garbage
  collection, but still completely occupies the underlying
  operating-system thread. GC-managed memory that is
  communicated directly through a @rhombus(dyn_capture) is
  automatically kept reachable @italic{and immobile} during
  the execution of the @rhombus(pille_body), so in most
  cases the possibility of parallel garbage collection is
  not a correctness concern.
}

@section{Handling Panics}

@doc(
  class hosted.Panic():
    extends Exn.Fail
){
  The kind of exception thrown when the body of a
  @rhombus(hosted.pille) form panics.
}

@section{Configuring the JIT}

@doc(
  fun hosted.configure_jit(
    ~ub_policy:
      ub_policy :: hosted.UbPolicy:
        hosted.UbPolicy.from_env.force(),
  ) :: Void
){
  (Re)Configures the JIT used for hosted execution, while
  also resetting its state (including discarding any
  compiled code).

  If this function is not called prior to executing a
  @rhombus(hosted.pille) expression, then it is as though it were
  called at that point with default values for all
  arguments.

  The JIT does not currently resolve method overloads or
  unification rules that were defined since the last
  (possibly-implicit) call to this function; thus, calling
  this function is currently necessary to ensure that
  newly-defined overloads or unification rules take effect
  for subsequent evaluations of @rhombus(hosted.pille)
  expressions. This is considered a bug, and should
  eventually be fixed.
}

@doc(
  enum hosted.UbPolicy
  | check
  | suppress
  | allow
){
  Models @tech{undefined behavior policies}.
}

@doc(
  def hosted.UbPolicy.from_env
    :: Delay.assume_of(hosted.UbPolicy)
){
  Resolves to the @tech{undefined behavior policy} implied
  by the @tt{PILLE_UB_POLICY} environment variable.
}
