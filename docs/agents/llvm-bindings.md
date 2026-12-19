# LLVM bindings (`pille-llvm-lib`)

`pille-llvm-lib` binds the LLVM C API by hand. Nothing is generated, so when Pille
needs an LLVM operation that isn't bound yet, you add it in two layers: a raw FFI
declaration in Racket, and a Rhombus method or property that wraps it.

Before you add anything, check whether you need a binding at all:

- **Intrinsics need no new binding.** `Builder.create_intrinsic_call(name, type_args,
  args)` looks an intrinsic up by name (`Module.functions.get_intrinsic`) and calls
  it, e.g. `builder.create_intrinsic_call("llvm.uadd.with.overflow", [ty], [a, b])`.
  `kernel/prim/simd.rhm` uses this a lot.
- **Search both layers** (`rg LLVMBuildFoo pille-llvm-lib`). The raw declaration
  sometimes exists without a wrapper, or the wrapper has a Rhombus-style name
  (`create_fp2si` for `LLVMBuildFPToSI`, `call_conv` for
  `LLVMGetFunctionCallConv`/`LLVMSetFunctionCallConv`).

## Layout

- `pille/llvm.rhm`: the public module, imported as `pille/llvm` (and usually
  bound as `llvm`). It imports every wrapper module and has an **explicit export
  list**, so a new veneer or enum must be added to it.
- `pille/private/llvm/llvm_c.rkt`: `#lang racket`. All raw FFI declarations.
  It loads `libLLVM` from `PILLE_LLVM_PREFIX` (see `paths.rhm`) and refuses to
  load unless `LLVMGetVersion` reports 23.x with x ≥ 1.
- `pille/private/llvm/*.rhm`: one module per LLVM concept (`builder.rhm`,
  `module.rhm`, `function.rhm`, `type.rhm`, `value.rhm`, `instruction.rhm`,
  `constant.rhm`, `orc.rhm`, ...). Each opens `"llvm_c.rkt"` and defines
  veneers over the raw pointers.
- `pille/private/llvm/enums.rhm`: `foreign_enum` definitions, which produce a
  Rhombus `enum` plus `encode_…`/`decode_…` functions to and from the C integer.

## The raw layer (`llvm_c.rkt`)

- `define-llvm` comes from `define-ffi-definer` with `#:provide
  provide-protected`, so **every declaration is exported automatically**; there's
  no separate `provide` to update.
- Reference types come from `define-ref-types` (`_LLVMValueRef`,
  `_LLVMTypeRef`, `_LLVMBuilderRef`, ...), each with a `/null` variant and a
  predicate `LLVM…Ref?`. Use the `/null` variant for results (or arguments) that
  can be `NULL`; the wrapper then declares the result as `maybe(...)`.
- Value subclasses get `LLVMIsA…` predicates from `define-value-subclasses`;
  add the class name there if you need a new instruction or constant veneer.
- Families of same-shaped functions share a macro: `define-binop-builders`,
  `define-unop-builders`, `define-cast-builders`. Add to the list instead of
  writing a new declaration.
- Conversions worth reusing: `_string/symbol/utf-8` (accepts a string or a
  symbol), `_string/message` (takes ownership of an LLVM-allocated message and
  disposes it), `_string/LLVMErrorRef/null` (turns an `LLVMErrorRef` into a
  message, then the declaration raises it), `_treelist` (passes a Rhombus list
  as a C array; pair it with an auto-filled length argument, as in
  `LLVMFunctionType`), `_bytes/LLVMMemoryBufferRef`.
- When the C API lacks a dedicated function, bind a general one under a more
  specific name with `#:c-id`, as `LLVMBuildPtrToAddr` does with `LLVMBuildCast`
  and a fixed opcode. Leave a comment saying why.
- Group declarations under the existing `;;;;` section headers, near related
  functions.

## The wrapper layer

Wrappers are Rhombus **veneers**, not classes, so a wrapped value is the raw
pointer itself and wrapping costs nothing at run time:

```rhombus
export veneer Builder(this :: satisfying(#{LLVMBuilderRef?})):
  constructor(context :: Context):
    LLVMCreateBuilderInContext(context)

  method position_at_end(block :: BasicBlock) :: Void:
    LLVMPositionBuilderAtEnd(this, block)
```

- Subtypes `extend` their parent veneer and check membership with an
  `LLVMIsA…` predicate (`Instruction`, `CallInst`, `ConstantInt`, ...) or with a
  kind check (`type.rhm`'s `is_token_type`, ...). Veneers that are only
  obtained from other calls use `constructor ~error`.
- Getters and setters are properties (`| name :: String: ...` and
  `| name := (value :: ...): ...`). Strings that LLVM returns are copied with
  `String.snapshot`.
- `Builder` methods are named `create_…` and take an optional `~name` (a string
  or symbol) for the result. The `unop_creators`, `binop_creators`, and
  `cast_creators` clauses in `builder.rhm` map method names to raw functions in
  bulk.
- Objects that LLVM allocates and Pille owns (`Context`, `Builder`,
  `TargetMachine`, `DataLayout`, ...) have a `dispose()` method. Callers pair it
  with `defer` (from `pille-lib`'s `util/defer.rhm`), as `Compiler.define_function`
  and `lowering.create_internal_function` do.

## Checklist for a new binding

1. Add the raw declaration to `llvm_c.rkt` (or extend a family macro).
2. Add a method or property to the matching veneer, or a new veneer in the
   matching module. A new veneer that uses a new `LLVMIsA…` predicate also needs
   the class name in `define-value-subclasses`.
3. Export any new veneer or enum from `pille/llvm.rhm`.
4. `raco setup --pkgs pille-llvm-lib pille-lib pille-spmd-lib pille`, since
   everything depends on these modules. There are no tests in this package;
   exercise the binding through a Pille test that uses it.
