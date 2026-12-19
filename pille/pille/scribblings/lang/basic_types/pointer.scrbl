#lang rhombus/scribble/manual

@(import:
    "common.rhm" open
    meta_label:
      rhombus/static:
        expose:
          Nat
      ffi:
        expose:
          ptr_t)

@title(~tag: "Basic_Types_Pointers"){Pointers}

@section{Untyped Pointers}

@doc(
  type RawPtr
){
  A byte-oriented native pointer with few guarantees. A
  @pille_specl_expr(RawPtr) may or may not refer to
  validly-dereferencable memory.

  In some regards a @pille_specl_expr(RawPtr) is like a
  @pille_specl_expr(USize) representing a memory
  address, but arithmetic on @pille_specl_expr(RawPtr)s
  carries additional restrictions to allow optimizers to
  better reason about aliasing.
}

@doc(
  property (specl RawPtr).null :: RawPtr

  property (ptr :: RawPtr).is_null :: Boolean
){}

@doc(
  method (ptr :: RawPtr).load(specl α :: !Erased) :: α

  method (ptr :: RawPtr).load(
    specl α :: !Erased,
    specl align :: alignment,
  ) :: α
){
  Loads a value of type @rhombus(α) from the memory at
  @rhombus(ptr), with an assumed alignment of
  @rhombus(align) (which defaults to
  @pille_specl_expr(α.byte_align)).

  It is @tech{managed undefined behavior} for @rhombus(ptr)
  to not have at least the alignment given by
  @rhombus(align).
}

@doc(
  method (ptr :: RawPtr).store(value :: !Erased as α) :: Void

  method (ptr :: RawPtr).store(
    value :: !Erased as α,
    specl align :: alignment,
  ) :: Void
){
  Stores @rhombus(value) to the memory at @rhombus(ptr),
  with an assumed alignment of @rhombus(align) (which
  defaults to @pille_specl_expr(α.byte_align)).

  It is @tech{managed undefined behavior} for @rhombus(ptr)
  to not have at least the alignment given by
  @rhombus(align).
}

@doc(
  method (ptr :: RawPtr).$add(offset :: Integral) :: RawPtr
){
  Forms a new @pille_specl_expr(RawPtr) by applying a
  byte-scale @rhombus(offset) to @rhombus(ptr).

  It is @tech{managed undefined behavior} for arithmetic
  overflow to occur in calculating the address of the
  resulting pointer; that is, for a positive
  @rhombus(offset) to displace @rhombus(ptr) ``backwards'',
  or for a negative @rhombus(offset) to displace
  @rhombus(ptr) ``forwards''.

  It is @tech{suppressible undefined behavior} for the
  result to point outside of the allocation pointed into by
  @rhombus(ptr), except that pointing to the first byte
  following the allocation (i.e. to the allocation's
  ``end'') is allowed. For instance, it is not legal to
  offset a @rhombus(ptr) that points into one allocation
  such that the result points into another, even if the
  distance between the two allocations is knowable. This
  restriction permits an optimizer to make stronger
  assumptions about pointer aliasing.
}

@doc(
  method (ptr :: RawPtr).$sub(amount :: BinaryInteger) :: RawPtr
){
  Equivalent to:
  @rhombusblock(#,(pille_expr(ptr + (-ISize.cast_exact(amount)))))
}

@doc(
  method (ptr :: RawPtr).$sub(specl amount :: int) :: RawPtr
){
  Equivalent to:
  @rhombusblock(#,(pille_expr(ptr + (-amount))))
}

@doc(
  method (ptr :: RawPtr).$add_unchecked(offset :: Integral) :: RawPtr

  method (ptr :: RawPtr).$sub_unchecked(amount :: Integral) :: RawPtr
){}

@doc(
  method (ptr :: RawPtr).$add_wrap(offset :: Integral) :: RawPtr

  method (ptr :: RawPtr).$sub_wrap(amount :: Integral) :: RawPtr
){}

@doc(
  method (ptr :: RawPtr).$sub(other :: RawPtr) :: ISize

  method (ptr :: RawPtr).$sub_unchecked(other :: RawPtr) :: ISize

  method (ptr :: RawPtr).$sub_wrap(other :: RawPtr) :: ISize
){}

@doc(
  method (ptr :: RawPtr).$eq(other :: RawPtr) :: Boolean
  method (ptr :: RawPtr).$ne(other :: RawPtr) :: Boolean
  method (ptr :: RawPtr).$lt(other :: RawPtr) :: Boolean
  method (ptr :: RawPtr).$le(other :: RawPtr) :: Boolean
  method (ptr :: RawPtr).$gt(other :: RawPtr) :: Boolean
  method (ptr :: RawPtr).$ge(other :: RawPtr) :: Boolean
){
  Provides the @pille_expr(==), @pille_expr(!=),
  @pille_expr(<), @pille_expr(<=), @pille_expr(>), and
  @pille_expr(>=) operations for @pille_specl_expr(RawPtr)s.

  These operations never have undefined behavior, though the
  results of order comparisons between pointers into
  different allocations are not generally well-specified.
}

@doc(
  method (specl RawPtr)
    .alloc(size :: CoercesTo(USize), align :: CoercesTo(USize)) :: RawPtr
){}

@doc(
  method (ptr :: RawPtr).free() :: Void
){}

@//=============================================================================
@section{Typed Pointers}

@doc(
  type Ptr(α :: type)
){
  A native pointer providing read-only acccess to instances
  of @rhombus(α).

  In contrast to a @pille_specl_expr(RawPtr), a
  @pille_specl_expr(Ptr) is guaranteed to be aligned to at
  least @pille_specl_expr(α.byte_align). There are no
  additional guarantees, however; a @pille_specl_expr(Ptr)
  may or may not point to dereferencable memory, and even if
  it does, it might not point to valid instances of
  @rhombus(α). A @pille_specl_expr(Ptr) is therefore more a
  declaration of intent than a semantic guarantee.
}

@doc(
  type PtrMut(α :: type)
){
  A native pointer providing read-write acccess to instances
  of @rhombus(α).

  In contrast to a @pille_specl_expr(RawPtr), a
  @pille_specl_expr(PtrMut) is guaranteed to be aligned to
  at least @pille_specl_expr(α.byte_align). There are no
  additional guarantees, however; a
  @pille_specl_expr(PtrMut) may or may not point to
  dereferencable memory, and even if it does, it might not
  point to valid instances of @rhombus(α). A
  @pille_specl_expr(PtrMut) is therefore more a declaration
  of intent than a semantic guarantee.
}

@doc(
  specl_bind.macro 'PtrTo($specl_bind)'
){
  Matches both @pille_specl_bind(Ptr(specl_bind)) and
  @pille_specl_bind(PtrMut(specl_bind)).
}

@doc(
  coercion (ptr :: PtrMut(α)) :: Ptr(α)
  unify(PtrMut(α), Ptr(α)): Ptr(α)
){
  A @pille_specl_expr(PtrMut(α)) can coerce to a
  @pille_specl_expr(Ptr(α)), dropping the ``write access''
  of the original @rhombus(ptr).
}

@doc(
  coercion (ptr :: PtrTo(_)) :: RawPtr
  unify(PtrTo(_), RawPtr): RawPtr
){}

@doc(
  method (specl φ && PtrTo(α)).from_raw(raw :: RawPtr) :: φ
){
  Creates a new @pille_specl_expr(Ptr) or
  @pille_specl_expr(PtrMut) from a
  @pille_specl_expr(RawPtr). It is @tech{managed undefined
  behavior} for @rhombus(raw) to not be aligned to at least
  @pille_specl_expr(α.byte_align).
}

@doc(
  property (specl PtrTo(_) as φ).null :: φ

  property (ptr :: PtrTo(_)).is_null :: Boolean
){}

@doc(
  property (ptr :: PtrTo(α)).raw :: RawPtr
  property (inout ptr :: PtrTo(α)).raw := (new_raw :: RawPtr)
){
  Provides access to the @pille_specl_expr(RawPtr)
  underlying a @pille_specl_expr(Ptr) or
  @pille_specl_expr(PtrMut).

  When assigning, it is @tech{managed undefined behavior}
  for @rhombus(new_raw) to not be aligned to at least
  @pille_specl_expr(α.byte_align).
}

@doc(
  method (ptr :: PtrTo(_)).$to_rhombus() :: RawPtr

  method (specl φ && PtrTo(_)).$from_rhombus(raw :: RawPtr) :: φ
){}

@doc(
  method (ptr :: PtrTo(!Erased as α) as φ).$add(offset :: Integral) :: φ

  method (ptr :: PtrTo(!Erased) as φ).$sub(amount :: Integral) :: φ
){
  Like the @pille_expr($add) and @pille_expr($sub) methods
  on @pille_specl_expr(RawPtr), except that the
  @rhombus(offset) or @rhombus(amount) is scaled by
  @pille_specl_expr(α.byte_stride).
}

@doc(
  method (ptr :: PtrTo(!Erased as α) as φ).$add_unchecked(
    offset :: Integral,
  ) :: φ

  method (ptr :: PtrTo(!Erased) as φ).$sub_unchecked(amount :: Integral) :: φ
){}

@doc(
  method (ptr :: PtrTo(!Erased as α) as φ).$add_wrap(offset :: Integral) :: φ

  method (ptr :: PtrTo(!Erased) as φ).$sub_wrap(amount :: Integral) :: φ
){}

@doc(
  method (ptr :: PtrTo(!Erased as α) as φ).$sub(other :: φ) :: ISize

  method (ptr :: PtrTo(!Erased as α) as φ).$sub_unchecked(other :: φ) :: ISize

  method (ptr :: PtrTo(!Erased as α) as φ).$sub_wrap(other :: φ) :: ISize
){}

@doc(
  method (ptr :: PtrTo(α)).$index_read() :: α
){
  Implements @pille_expr(ptr[]) as equivalent to
  @pille_expr(ptr.raw.load(α)).
}

@doc(
  method (ptr :: PtrTo(α)).$index_read(idx :: Integral) :: α
){
  Implements @pille_expr(ptr[idx]) as equivalent to
  @pille_expr((ptr + idx).raw.load(α)).
}

@doc(
  method (ptr :: PtrMut(α)).$index_write(value :: α) :: Void
){
  Implements @pille_expr(ptr[] := value) as equivalent to
  @pille_expr(ptr.raw.store(value)).
}

@doc(
  method (ptr :: PtrMut(α)).$index_write(idx :: Integral, value :: α)
    :: Void
){
  Implements @pille_expr(ptr[idx] := value) as equivalent to
  @pille_expr((ptr + idx).raw.store(value)).
}

@doc(
  method (ptr :: φ && PtrTo(α)).$eq(other :: φ) :: Boolean
  method (ptr :: φ && PtrTo(α)).$ne(other :: φ) :: Boolean
  method (ptr :: φ && PtrTo(α)).$lt(other :: φ) :: Boolean
  method (ptr :: φ && PtrTo(α)).$le(other :: φ) :: Boolean
  method (ptr :: φ && PtrTo(α)).$gt(other :: φ) :: Boolean
  method (ptr :: φ && PtrTo(α)).$ge(other :: φ) :: Boolean
){
  Like the corresponding methods on
  @pille_specl_expr(RawPtr).
}

@doc(
  method (specl PtrMut(!Erased as α)).alloc() :: PtrMut(α)
){}

@doc(
  method (ptr :: PtrMut(_)).free() :: Void
){}

@doc(
  method (specl PtrMut(!Erased as α)).new(init :: CoercesTo(α))
    :: PtrMut(α)

  fun PtrMut.new(init :: !Erased as α) :: PtrMut(α)
){}

@//=============================================================================
@section{Slices}

A @deftech{slice} is a pointer paired with a length,
representing a contiguous span of memory.

@doc(
  struct RawSlice:
    ptr :: RawPtr
    len :: USize

  struct Slice(α :: type):
    ptr :: Ptr(α)
    len :: USize

  struct SliceMut(α :: type):
    ptr :: PtrMut(α)
    len :: USize
){}

@doc(
  specl_bind.macro 'SliceOf($specl_bind)'
){
  Matches both @pille_specl_bind(Slice(specl_bind)) and
  @pille_specl_bind(SliceMut(specl_bind)).
}

@doc(
  specl_bind.macro 'AnySlice'
){
  Matches all @pille_specl_expr(RawSlice),
  @pille_specl_expr(Slice), and @pille_specl_expr(SliceMut)
  types.
}

@doc(
  specl.property (RawSlice).Ptr:
    RawPtr

  specl.property (Slice(α)).Ptr:
    Ptr(α)

  specl.property (SliceMut(α)).Ptr:
    PtrMut(α)
){
  Provides uniform access to any slice type's corresponding
  pointer type.
}

@doc(
  coercion (src :: SliceMut(α)) :: Slice(α)
){}

@doc(
  coercion (src :: SliceOf(_)) :: RawSlice
){}

@doc(
  method (s :: AnySlice as σ).$to_rhombus() :: Tuple(σ.Ptr, USize)

  method (specl AnySlice as σ).$from_rhombus(parts) :: σ
){
  Overloads that make slices @tech{interoperable} with
  Rhombus as @rhm_annot([ptr_t, Nat]) tuples.
}

@doc(
  method (s :: SliceOf(α))
    .$index_read(i :: Integral) :: α

  method (s :: SliceMut(α))
    .$index_write(i :: Integral, val :: CoercesTo(α)) :: Void
){
  Overloads providing indexed access to the elements of a
  slice.
}

@doc(
  property (s :: SliceOf(_)).$start_index :: USize
  property (s :: SliceOf(_)).$end_index :: USize
  method (s :: SliceOf(_)).$next_index(i :: USize) :: USize
){
  Overloads that allow slices to act as sequences (in forms
  like @pille_expr(for)).
}

@doc(
  property (s :: SliceOf(_)).indices :: Range(USize)
){
  Provides convenient access to a @pille_specl_expr(Range)
  of the valid indices into slice.
}

@doc(
  method (s :: AnySlice as σ)
    .$index_read(rng :: Range(Integral)) :: σ

  method (s :: AnySlice as σ)
    .$index_read(rng :: RangeFrom(Integral)) :: σ

  method (s :: AnySlice as σ)
    .$index_read(rng :: RangeTo(Integral)) :: σ

  method (s :: AnySlice as σ)
    .$index_read(rng :: RangeFull) :: σ
){
  Overloads for constructing sub-slices with
  @pille_expr(#%index) notation.
}

@doc(
  method (specl RawSlice)
    .alloc(size :: CoercesTo(USize), align :: CoercesTo(USize))
    :: RawSlice

  method (specl SliceMut(!Erased as α))
    .alloc(size :: CoercesTo(USize)) :: SliceMut(α)
){}

@doc(
  method (s :: RawSlice).free() :: Void

  method (s :: SliceMut(_)).free() :: Void
){}

@doc(
  method (specl SliceMut(!Erased as α))
    .fill_new(size :: CoercesTo(USize), init :: CoercesTo(α))
    :: SliceMut(α)

  fun SliceMut.new(size :: CoercesTo(USize), init :: !Erased as α)
    :: SliceMut(α)
){}

@//=============================================================================
@section{Inspecting Memory Layout}

@doc(
  specl_annot.macro 'Erased'
  specl_bind.macro 'Erased'
){}

@doc(
  specl_annot.macro 'alignment'

  specl.property (α :: type).byte_size :: nat

  specl.property (α :: type).byte_align :: alignment

  specl.property (α :: type).byte_stride :: nat
){}
