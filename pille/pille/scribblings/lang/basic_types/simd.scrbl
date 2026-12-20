#lang rhombus/scribble/manual

@(import:
    "common.rhm" open)

@title(~tag: "Basic_Types_SIMD_Vectors"){SIMD Vectors}

@section{Dense Vectors}

@doc(
  type Simd(element :: Simd.Scalar, length :: pos_int)
){
  A fixed-length array specialized for operations that
  process elements in parallel.

  Uses of @pille_specl_expr(Simd) types, and their
  corresponding methods, serve as non-binding directives for
  code generation to use the target's corresponding
  @wikipedia_simd registers and instructions. It is legal to
  use @pille_specl_expr(Simd) types or operations that the
  target does not natively support, in which case code
  generation will fall back to ``software'' implementations
  (often using smaller vectors or scalars).
}

@doc(
  specl_annot.macro 'Simd.Scalar'
  specl_bind.macro 'Simd.Scalar'
){
  Matches types which can serve as elements of
  @pille_specl_expr(Simd) vectors, including:
  @itemlist(
    @item{@pille_specl_expr(Boolean)},
    @item{all @pille_specl_bind(BinaryInteger) types},
    @item{all @pille_specl_bind(FloatingPoint) types},
    @item{all @pille_specl_expr(RawPtr),
          @pille_specl_expr(Ptr), and
          @pille_specl_expr(PtrMut) types},
    @item{all @pille_specl_bind(Tuple) types with a single
          non-erased element type that is also
          @pille_specl_bind(Simd.Scalar)},
    @item{and all @pille_global_defn(struct)-defined types
          with a single non-erased field type that is also
          @pille_specl_bind(Simd.Scalar).})
}

@doc(
  coercion (elem :: (Simd.Scalar || Specl(_)) as σ)
    :: Simd(CoercesFrom(σ) as δ, _)
){
  The ``broadcasting'' coercion: the result is a
  @pille_specl_expr(Simd) value which holds a copy of
  @pille_expr(elem :: δ) in each lane.
}

@doc(
  coercion (src :: Simd(UInt(ws), n))
    :: Simd(UInt(wd), n):
      ~when ws < wd

  coercion (src :: Simd(UInt(ws), n))
    :: Simd(Int(wd), n):
      ~when ws < wd

  coercion (src :: Simd(Int(ws), n))
    :: Simd(Int(wd), n):
      ~when ws < wd

  coercion (src :: Simd(Float, n))
    :: Simd(Double, n)

  coercion (src :: Simd(UInt(w), n))
    :: Simd(Float, n):
      ~when w ≤ 24

  coercion (src :: Simd(Int(w), n))
    :: Simd(Float, n):
      ~when w ≤ 24

  coercion (src :: Simd(UInt(w), n))
    :: Simd(Double, n):
      ~when w ≤ 53

  coercion (src :: Simd(Int(w), n))
    :: Simd(Double, n):
      ~when w ≤ 53
){
  Standard arithmetic coercions, but lifted to apply
  lanewise to @pille_specl_expr(Simd) values.
}

@doc(
  coercion (src :: Simd(PtrMut(α), n)) :: Simd(Ptr(α), n)

  coercion (src :: Simd(PtrTo(_), n)) :: Simd(RawPtr, n)
){}

@doc(
  unify(Simd(α, n), (Simd.Scalar || Specl(_)) as β):
    Simd(unify(α, β), n)

  unify(Simd(α, n), Simd(β, n)):
    Simd(unify(α, β), n)
){
  @tech{Type unification} rules to use when at least one of
  the types is a @pille_specl_expr(Simd) type.
}

@doc(
  method (rhs :: Simd(Bitwise, _) as α).$not() :: α
  method (lhs :: Simd(Bitwise, _) as α).$and(rhs :: α) :: α
  method (lhs :: Simd(Bitwise, _) as α).$or(rhs :: α) :: α
  method (lhs :: Simd(Bitwise, _) as α).$xor(rhs :: α) :: α

  method (lhs :: Simd(BinaryInteger || FloatingPoint, _) as α).$add(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger || FloatingPoint, _) as α).$sub(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger || FloatingPoint, _) as α).$mul(rhs :: α) :: α
  method (rhs :: Simd(Int(_) || FloatingPoint, _) as α).$neg() :: α

  method (lhs :: Simd(BinaryInteger, _) as α).$add_wrap(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$sub_wrap(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$mul_wrap(rhs :: α) :: α
  method (rhs :: Simd(BinaryInteger, _) as α).$neg_wrap() :: α

  method (lhs :: Simd(BinaryInteger, _) as α).$add_unchecked(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$sub_unchecked(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$mul_unchecked(rhs :: α) :: α
  method (rhs :: Simd(Int(_), _) as α).$neg_unchecked() :: α

  method (lhs :: Simd(BinaryInteger, _) as α).$div_trunc(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$div_floor(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$div_ceil(rhs :: α) :: α
  method (lhs :: Simd(UInt(_) || FloatingPoint, _) as α).$div(rhs :: α) :: α

  method (lhs :: Simd(BinaryInteger, _) as α).$div_trunc_unchecked(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$div_floor_unchecked(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$div_ceil_unchecked(rhs :: α) :: α
  method (lhs :: Simd(UInt(_), _) as α).$div_unchecked(rhs :: α) :: α

  method (lhs :: Simd(BinaryInteger || FloatingPoint, _) as α).$rem_trunc(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$rem_floor(rhs :: α) :: α
  method (lhs :: Simd(Int(_), _) as α).$rem_ceil(rhs :: α) :: α
  method (lhs :: Simd(UInt(_), _) as α).$rem(rhs :: α) :: α

  method (lhs :: Simd(BinaryInteger, _) as α).$rem_trunc_unchecked(rhs :: α) :: α
  method (lhs :: Simd(BinaryInteger, _) as α).$rem_floor_unchecked(rhs :: α) :: α
  method (lhs :: Simd(Int(_), _) as α).$rem_ceil_unchecked(rhs :: α) :: α
  method (lhs :: Simd(UInt(_), _) as α).$rem_unchecked(rhs :: α) :: α
){
  Overloads for a variety of operators, lifted to
  @pille_specl_expr(Simd) values by applying them
  independently along each lane.
}

@doc(
  method (lhs :: Simd(Bitwise || FloatingPoint, n) as α).$eq(rhs :: α) :: Simd(Boolean, n)
  method (lhs :: Simd(Bitwise || FloatingPoint, n) as α).$ne(rhs :: α) :: Simd(Boolean, n)
  method (lhs :: Simd(BinaryInteger || FloatingPoint, n) as α).$lt(rhs :: α) :: Simd(Boolean, n)
  method (lhs :: Simd(BinaryInteger || FloatingPoint, n) as α).$gt(rhs :: α) :: Simd(Boolean, n)
  method (lhs :: Simd(BinaryInteger || FloatingPoint, n) as α).$le(rhs :: α) :: Simd(Boolean, n)
  method (lhs :: Simd(BinaryInteger || FloatingPoint, n) as α).$ge(rhs :: α) :: Simd(Boolean, n)
){}

@doc(
  method (lhs :: Simd(FloatingPoint, _) as α).$pow(rhs :: α) :: α
  method (a :: Simd(FloatingPoint, _) as α).$mul_add(b :: α, c :: α) :: α
  method (x :: Simd(FloatingPoint, _) as α).$abs() :: α
  method (x :: Simd(FloatingPoint, _) as α).$floor() :: α
  method (x :: Simd(FloatingPoint, _) as α).$ceil() :: α
  method (x :: Simd(FloatingPoint, _) as α).$trunc() :: α
  method (x :: Simd(FloatingPoint, _) as α).$round() :: α
  method (x :: Simd(FloatingPoint, _) as α).$sqrt() :: α
  method (x :: Simd(FloatingPoint, _) as α).$exp() :: α
  method (x :: Simd(FloatingPoint, _) as α).$sin() :: α
  method (x :: Simd(FloatingPoint, _) as α).$cos() :: α
  method (x :: Simd(FloatingPoint, _) as α).$tan() :: α
  method (x :: Simd(FloatingPoint, _) as α).$asin() :: α
  method (x :: Simd(FloatingPoint, _) as α).$acos() :: α
){}

@doc(
  method (lhs :: Simd(BinaryInteger, n) as α)
    .$shl(rhs :: Integral || Simd(BinaryInteger, n)) :: α
  method (lhs :: Simd(BinaryInteger, n) as α)
    .$shr(rhs :: Integral || Simd(BinaryInteger, n)) :: α

  method (lhs :: Simd(BinaryInteger, n) as α)
    .$shl_wrap(rhs :: Integral || Simd(BinaryInteger, n)) :: α
  method (lhs :: Simd(BinaryInteger, n) as α)
    .$shr_wrap(rhs :: Integral || Simd(BinaryInteger, n)) :: α

  method (lhs :: Simd(BinaryInteger, n) as α)
    .$shl_unchecked(rhs :: Integral || Simd(BinaryInteger, n)) :: α
  method (lhs :: Simd(BinaryInteger, n) as α)
    .$shr_unchecked(rhs :: Integral || Simd(BinaryInteger, n)) :: α

  method (lhs :: BinaryInteger as α)
    .$shl(rhs :: Simd(BinaryInteger, n)) :: Simd(α, n)
  method (lhs :: BinaryInteger as α)
    .$shr(rhs :: Simd(BinaryInteger, n)) :: Simd(α, n)
  method (lhs :: BinaryInteger as α)
    .$shl_wrap(rhs :: Simd(BinaryInteger, n)) :: Simd(α, n)
  method (lhs :: BinaryInteger as α)
    .$shr_wrap(rhs :: Simd(BinaryInteger, n)) :: Simd(α, n)
  method (lhs :: BinaryInteger as α)
    .$shl_unchecked(rhs :: Simd(BinaryInteger, n)) :: Simd(α, n)
  method (lhs :: BinaryInteger as α)
    .$shr_unchecked(rhs :: Simd(BinaryInteger, n)) :: Simd(α, n)
){}

@doc(
  method (specl Simd(BinaryInteger, n) as δ)
    .cast_exact(src :: Integral || Simd(BinaryInteger, n)) :: δ

  method (specl Simd(BinaryInteger, n) as δ)
    .cast_exact_unchecked(src :: BinaryInteger || Simd(BinaryInteger, n)) :: δ

  method (specl Simd(BinaryInteger, n) as δ)
    .cast_wrap(src :: Integral || Simd(BinaryInteger, n)) :: δ
){}

@doc(
  method (specl Simd(FloatingPoint, n) as δ)
    .cast(src :: FloatingPoint || Integral || Simd(FloatingPoint || BinaryInteger, n)) :: δ

  method (specl Simd(BinaryInteger, n) as δ)
    .cast_sat(src :: FloatingPoint || Simd(FloatingPoint, n)) :: δ
){}

@doc(
  method (smd :: Simd(Bitwise as α, _)).reduce_and() :: α
  method (smd :: Simd(Bitwise as α, _)).reduce_or() :: α
  method (smd :: Simd(Bitwise as α, _)).reduce_xor() :: α
){
  Parallel reduction operations: these are equivalent to a
  serial reduction that folds over one lane at a time, but
  may be implemented more efficiently.
}

@doc(
  method (smd :: Simd(Boolean, _)).all() :: Boolean
  method (smd :: Simd(Boolean, _)).any() :: Boolean
  method (smd :: Simd(Boolean, _)).parity() :: Boolean
){
  Equivalent to the @tt{reduce_and}, @tt{reduce_or}, and
  @tt{reduce_xor} methods, respectively. These names are
  intended for when @rhombus(smd) represents the result of
  some logical predicate.
}

@doc(
  method (test :: Simd(Boolean, n)).select(then :: τ, else :: ε) :: α:
    ~where Simd(_, n) as α = unify(τ, ε)

  method (test :: Simd(Boolean, n)).select(then :: τ, else :: ε) :: Simd(α, n):
    ~where Simd.Scalar as α = unify(τ, ε)
){}

@doc(
  property (specl Simd(RawPtr || PtrTo(_), _) as φ).null :: φ

  property (ptrs :: Simd(RawPtr || PtrTo(_), n)).is_null :: Simd(Boolean, n)
){}

@doc(
  method (ptrs :: Simd(RawPtr, n)).load(specl α :: Simd.Scalar) :: Simd(α, n)

  method (ptrs :: Simd(RawPtr, n)).load(
    specl α :: Simd.Scalar,
    specl align :: alignment,
  ) :: Simd(α, n)

  method (ptrs :: Simd(RawPtr, n)).store(values :: Simd(α, n)) :: Void

  method (ptrs :: Simd(RawPtr, n)).store(
    values :: Simd(_, n),
    specl align :: alignment,
  ) :: Void
){}

@doc(
  method (ptrs :: Simd(RawPtr, n))
    .$add(offset :: Integral || Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptrs :: Simd(RawPtr, n))
    .$sub(amount :: Integral || Simd(BinaryInteger, n)) :: Simd(RawPtr, n)

  method (ptrs :: Simd(RawPtr, n))
    .$add_unchecked(offset :: Integral || Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptrs :: Simd(RawPtr, n))
    .$sub_unchecked(amount :: Integral || Simd(BinaryInteger, n)) :: Simd(RawPtr, n)

  method (ptrs :: Simd(RawPtr, n))
    .$add_wrap(offset :: Integral || Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptrs :: Simd(RawPtr, n))
    .$sub_wrap(amount :: Integral || Simd(BinaryInteger, n)) :: Simd(RawPtr, n)

  method (ptr :: RawPtr).$add(offsets :: Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptr :: RawPtr).$sub(amounts :: Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptr :: RawPtr).$add_unchecked(offsets :: Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptr :: RawPtr).$sub_unchecked(amounts :: Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptr :: RawPtr).$add_wrap(offsets :: Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
  method (ptr :: RawPtr).$sub_wrap(amounts :: Simd(BinaryInteger, n)) :: Simd(RawPtr, n)
){}

@doc(
  method (ptrs :: Simd(RawPtr, n)).$sub(others :: Simd(RawPtr, n)) :: Simd(ISize, n)

  method (ptrs :: Simd(RawPtr, n))
    .$sub_unchecked(others :: Simd(RawPtr, n)) :: Simd(ISize, n)

  method (ptrs :: Simd(RawPtr, n))
    .$sub_wrap(others :: Simd(RawPtr, n)) :: Simd(ISize, n)
){}

@doc(
  method (ptrs :: Simd(RawPtr, n)).$eq(others :: Simd(RawPtr, n)) :: Simd(Boolean, n)
  method (ptrs :: Simd(RawPtr, n)).$ne(others :: Simd(RawPtr, n)) :: Simd(Boolean, n)
  method (ptrs :: Simd(RawPtr, n)).$lt(others :: Simd(RawPtr, n)) :: Simd(Boolean, n)
  method (ptrs :: Simd(RawPtr, n)).$le(others :: Simd(RawPtr, n)) :: Simd(Boolean, n)
  method (ptrs :: Simd(RawPtr, n)).$gt(others :: Simd(RawPtr, n)) :: Simd(Boolean, n)
  method (ptrs :: Simd(RawPtr, n)).$ge(others :: Simd(RawPtr, n)) :: Simd(Boolean, n)
){}

@doc(
  method (specl Simd(PtrTo(α), n) as φ).from_raw(raws :: Simd(RawPtr, n)) :: φ
){}

@doc(
  property (ptrs :: Simd(PtrTo(_), n)).raw :: Simd(RawPtr, n)

  property (inout ptrs :: Simd(PtrTo(_), n))
    .raw := (new_raws :: Simd(RawPtr, n))
){}

@doc(
  method (ptrs :: Simd(PtrTo(!Erased), n) as φ)
    .$add(offset :: Integral || Simd(BinaryInteger, n)) :: φ
  method (ptrs :: Simd(PtrTo(!Erased), n) as φ)
    .$sub(amount :: Integral || Simd(BinaryInteger, n)) :: φ

  method (ptrs :: Simd(PtrTo(!Erased), n) as φ)
    .$add_unchecked(offset :: Integral || Simd(BinaryInteger, n)) :: φ
  method (ptrs :: Simd(PtrTo(!Erased), n) as φ)
    .$sub_unchecked(amount :: Integral || Simd(BinaryInteger, n)) :: φ

  method (ptrs :: Simd(PtrTo(!Erased), n) as φ)
    .$add_wrap(offset :: Integral || Simd(BinaryInteger, n)) :: φ
  method (ptrs :: Simd(PtrTo(!Erased), n) as φ)
    .$sub_wrap(amount :: Integral || Simd(BinaryInteger, n)) :: φ

  method (ptr :: PtrTo(!Erased) as φ).$add(offsets :: Simd(BinaryInteger, n)) :: Simd(φ, n)
  method (ptr :: PtrTo(!Erased) as φ).$sub(amounts :: Simd(BinaryInteger, n)) :: Simd(φ, n)
  method (ptr :: PtrTo(!Erased) as φ)
    .$add_unchecked(offsets :: Simd(BinaryInteger, n)) :: Simd(φ, n)
  method (ptr :: PtrTo(!Erased) as φ)
    .$sub_unchecked(amounts :: Simd(BinaryInteger, n)) :: Simd(φ, n)
  method (ptr :: PtrTo(!Erased) as φ)
    .$add_wrap(offsets :: Simd(BinaryInteger, n)) :: Simd(φ, n)
  method (ptr :: PtrTo(!Erased) as φ)
    .$sub_wrap(amounts :: Simd(BinaryInteger, n)) :: Simd(φ, n)
){}

@doc(
  method (ptrs :: Simd(PtrTo(!Erased), n) as φ).$sub(others :: φ) :: Simd(ISize, n)

  method (ptrs :: Simd(PtrTo(!Erased), n) as φ).$sub_unchecked(others :: φ) :: Simd(ISize, n)

  method (ptrs :: Simd(PtrTo(!Erased), n) as φ).$sub_wrap(others :: φ) :: Simd(ISize, n)
){}

@doc(
  method (ptrs :: Simd(PtrTo(α), n)).$index_read() :: Simd(α, n)

  method (ptrs :: Simd(PtrTo(α), n))
    .$index_read(idx :: Integral || Simd(BinaryInteger, n)) :: Simd(α, n)

  method (ptr :: PtrTo(α)).$index_read(idxs :: Simd(BinaryInteger, n)) :: Simd(α, n)

  method (ptrs :: Simd(PtrMut(α), n)).$index_write(values :: Simd(α, n)) :: Void

  method (ptrs :: Simd(PtrMut(α), n)).$index_write(
    idx :: Integral || Simd(BinaryInteger, n),
    values :: Simd(α, n),
  ) :: Void

  method (ptr :: PtrMut(α)).$index_write(
    idxs :: Simd(BinaryInteger, n),
    values :: Simd(α, n),
  ) :: Void
){}

@doc(
  method (s :: SliceOf(α))
    .$index_read(idxs :: Simd(BinaryInteger, n)) :: Simd(α, n)

  method (s :: SliceMut(α))
    .$index_write(
      idxs :: Simd(BinaryInteger, n),
      vals :: CoercesTo(Simd(α, n)),
    ) :: Void
){}

@doc(
  method (ptrs :: Simd(PtrTo(_), n) as φ).$eq(others :: φ) :: Simd(Boolean, n)
  method (ptrs :: Simd(PtrTo(_), n) as φ).$ne(others :: φ) :: Simd(Boolean, n)
  method (ptrs :: Simd(PtrTo(_), n) as φ).$lt(others :: φ) :: Simd(Boolean, n)
  method (ptrs :: Simd(PtrTo(_), n) as φ).$le(others :: φ) :: Simd(Boolean, n)
  method (ptrs :: Simd(PtrTo(_), n) as φ).$gt(others :: φ) :: Simd(Boolean, n)
  method (ptrs :: Simd(PtrTo(_), n) as φ).$ge(others :: φ) :: Simd(Boolean, n)
){}

@section{Sparse Vectors}

@doc(
  type SparseSimd(element :: type, length :: pos_int)
){
  Models a @pille_specl_expr(Simd) value which is ``sparse''
  in the sense that some lanes might not hold meaningful
  values. More precisely, a @pille_specl_expr(SparseSimd)
  value can have @deftech{undefined lanes}, and any attempt
  to access an undefined lane results in @tech{managed
  undefined behavior}.
}

@doc(
  coercion (src :: σ) :: SparseSimd(α, n):
    ~priority fallback
    ~when σ coerces_to Simd(α, n)
){
  Coerces @rhombus(src) to a @pille_specl_expr(SparseSimd)
  type whenever it could coerce to (or is) the corresponding
  @pille_specl_expr(Simd) type. The resulting value never
  has @tech{undefined lanes}.
}

@doc(
  coercion (src :: SparseSimd(UInt(ws), n))
    :: SparseSimd(UInt(wd), n):
      ~when ws < wd

  coercion (src :: SparseSimd(UInt(ws), n))
    :: SparseSimd(Int(wd), n):
      ~when ws < wd

  coercion (src :: SparseSimd(Int(ws), n))
    :: SparseSimd(Int(wd), n):
      ~when ws < wd
){
  Standard arithmetic coercions, but lifted to apply
  lanewise to @pille_specl_expr(SparseSimd) values. Each
  @tech{undefined lane} in the @rhombus(src) is also
  undefined in the result.
}

@doc(
  method (mask :: Simd(Boolean, n))
    .sparse_not(smd :: γ && SparseSimd(Bitwise, n)) :: γ

  method (mask :: Simd(Boolean, n))
    .sparse_add(lhs :: α, rhs :: β,) :: γ:
      ~where γ && SparseSimd(Int(_), n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_add(lhs :: α, rhs :: β) :: γ:
      ~where γ && SparseSimd(UInt(_), n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_sub(lhs :: α, rhs :: β,) :: γ:
      ~where γ && SparseSimd(Int(_), n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_sub(lhs :: α, rhs :: β) :: γ:
      ~where γ && SparseSimd(UInt(_), n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_mul(lhs :: α, rhs :: β) :: γ:
      ~where γ && SparseSimd(Int(_), n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_mul(lhs :: α, rhs :: β) :: γ:
      ~where γ && SparseSimd(UInt(_), n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_and(lhs :: α, rhs :: β) :: γ:
      ~where γ && SparseSimd(Bitwise, n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_or(lhs :: α, rhs :: β) :: γ:
      ~where γ && SparseSimd(Bitwise, n) = unify(α, β)

  method (mask :: Simd(Boolean, n))
    .sparse_xor(lhs :: α, rhs :: β) :: γ:
      ~where γ && SparseSimd(Bitwise, n) = unify(α, β)
){
  Sparse lanewise versions of standard arithmetic and
  logical operations: the operation is performed only along
  lanes for which the @rhombus(mask) holds a @rhombus(#true)
  value.

  The @rhombus(mask) must disable (i.e. hold a
  @rhombus(#false) value for) any lanes which are undefined
  in the sparse operand(s), else the operation has
  @tech{managed undefined behavior}. Moreover, the undefined
  lanes in the result are precisely those which the
  @rhombus(mask) disables (even if they were defined the
  operand(s)).

  These operations also inherit the (managed) undefined
  behavior of their scalar counterparts, if any; such
  undefined behavior can only occur on lanes enabled by the
  @rhombus(mask).
}

@doc(
  method (mask :: μ && Simd(Boolean, n))
    .sparse_refine_mask(test :: SparseSimd(Boolean, n)) :: μ
){
  Refines @rhombus(mask) (potentially disabling more lanes)
  according to @rhombus(test); specifically, the
  @rhombus(#true) lanes in the result are exactly those
  which are @rhombus(#true) in both @rhombus(mask) and
  @rhombus(test).

  It is @tech{managed undefined behavior} for the
  @rhombus(mask) to enable any @tech{undefined lane} in
  @rhombus(test).
}

@doc(
  method (mask :: Simd(Boolean, n))
    .sparse_select(
      test :: SparseSimd(Boolean, n),
      fst :: α,
      snd :: β,
    ) :: γ:
      ~where γ && SparseSimd(_, n) = unify(α, β)
){
  Performs sparse lanewise selection between
  @pille_expr(fst :: γ) and @pille_expr(snd :: γ) according
  to @rhombus(test); specifically, each lane in the result
  is equal to the corresponding lane in
  @pille_expr(fst :: γ) if the corresponding lane in
  @rhombus(test) holds @rhombus(#true), else it is equal to
  the corresponding lane in @pille_expr(snd :: γ).

  It is @tech{managed undefined behavior} for the
  @rhombus(mask) to enable ay @tech{undefined lane} in
  @rhombus(test); moreover, any lane that is selected from
  @pille_expr(fst :: γ) or @pille_expr(snd :: γ) must have a
  defined value.
}

@doc(
  method (mask :: Simd(Boolean, n))
    .sparse_assign(
      inout dst :: δ && SparseSimd(_, n),
      src :: CoercesTo(δ),
    ) :: Void
){
  Performs sparse lanewise assignment from
  @pille_expr(src :: δ) to @rhombus(dst); specifically, the
  value of each @rhombus(mask)-enabled lane in @rhombus(dst)
  is set to the value of the corresponding lane in
  @pille_expr(src :: δ), and no change is made for
  mask-disabled lanes.

  It is @tech{managed undefined behavior} for the
  @rhombus(mask) to enable any @tech{undefined lane} in
  @pille_expr(src :: δ). Undefined lanes in @rhombus(dst)
  @italic{do not} cause undefined behavior; on the contrary,
  any lane assigned to in @rhombus(dst) becomes defined if
  it was not previously.
}
