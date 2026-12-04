## 1. Stops

None. All six items are fixed, and nothing in the library, the examples or an existing test steps by index into an `SArray` the walk stores whole. A grep found no such `SArray` in use. The gate and the examples runner are green with F3 in.

## 2. Per item

**F1.** In `src/leaves.jl`, the generic `_leaf_values` arm now reads `isbits(value) && !_opaque(typeof(value)) ? … : (value,)`, with a comment. The `Tuple` and `NamedTuple` arms needed no change: a tuple is never a `Function`, so for a concrete tuple `isbits` and `!_opaque` agree.
- **Tests:**
  - `test_leaves.jl`: `_leaf_values` of a closure with a capture and of a captureless one, alone and beside a `Float64` in a tuple. Each gives one value (4 assertions).
  - `test_build.jl`: new testset "a function type beside a walked `Float64` is one opaque leaf at every activation and under linearization (§4.3, D-507)". It covers `Tuple{Scaler,Float64}` and `ScalerHolder{Scaler,Float64}` (`Scaler <: Function`). Each is built at `(Float64, ProbeDual)`, its cell is `retype(ProbeDual, P)`, and `linearize` gives A ≈ -1 and C ≈ 1. New fixtures: `Scaler`, `ScalerHolder`, `ScalesInput{P}` (a `UnionAll`, so the sweep never sees it), `scaled`, and two `emitted` methods.
- **Mutant X1** (fix reverted): RED at `test_build.jl:1223` and `test_leaves.jl:251-252`.
- **The sweep.** Every walk over a value or a type, and whether it stops where `_opaque` does:
  - `nleaves` and `leaf_types` (leaves.jl): stop at `_opaque(P)`. `leaf_eltypes` reads `leaf_types`.
  - `_leaf_names!`, `_unstorable_position`, `_reconstruct_expr`, `_flatten_expr`, `_mreconstruct_expr`, `_mflatten_expr`: stop at `_atom`, which is Real ∪ Enum ∪ `_opaque`. So do `reconstruct`, `flatten!` and `flatten_state!` built over them. `_unstorable_position` tests mutability first, which agrees with `_opaque` excluding mutable types.
  - `_leaf_values` (leaves.jl): fixed, as above.
  - The value walks over it, `_embed` (build.jl:156), `_drop_partials` (model.jl:207), `retype_value` (leaves.jl) and `establish_defaults!` (build.jl:1395, over `x`, which holds only `Float64` or an `SArray` of it), now agree through it.
  - `_accepts` (leaves.jl): stops at `_opaque` at a store and enters at a wire (D-264). It walks parameters, not leaves.
  - `retype`, `_walked_type`, `_holds_marker`: walk type parameters, not leaves. By R2 a function type's parameters follow the scalar, so this is not a disagreement.
  - `resolve_leaf` (readers.jl): the `.name` arm already checked `_opaque`; the index arm checks it now (F3). `walk_steps` and `_seed_site!` follow `resolve_leaf`.
  - `_kind_marker` (descriptor.jl): `Function` gives opaque; `_struct_fields` requires isbits; the `SArray` arm now checks `_opaque` (F3). It agrees on every row.
  - `_walking_leaf` (build.jl:974), `_seeded_into_pinned` (conditions.jl:677), `_leaf_offset` (conditions.jl:588) and placement (`place!` and the root-input checks, build.jl:395-455): all go through `leaf_types`, `leaf_names`, `nleaves` or `unstorable_position`, so they agree.
  - `probe_value`'s chain (declare.jl): a function type at a root input is refused `:handle_at_root` before the chain runs, and so is one nested in a tuple, since `leaf_types` puts it among the leaves.
  - Not leaf walks: `assembly.jl:718` (the store-field check `isbits || Symbol`; `s` and `m` are held whole in a `Ref`), `library.jl:270` (`Fields{V}` unbundles one level of its own input), and `checkpoint.jl:202`.

**F2.** In `src/linearize.jl`, the `linearize` docstring loses "A root input whose value does not convert to the seeded scalar is refused as `ConditionResolution`." The sentence carried no citation, so the citation set is unchanged (rule 34). No replacement is needed, because nothing is refused there (rule 32). There is no test or mutant, since the fix is to a docstring only.

**F3 (C9).**
- `src/readers.jl` `resolve_leaf`: after the `<: SArray` check, `_opaque(in_hand)` returns `LeafRefusal(:opaque_leaf, …)`. The docstring now says "an `SArray` the walk opens".
- `src/descriptor.jl` `_kind_marker`: the `SArray` arm returns `(kind = "opaque",)` when `_opaque`, and the comment says so.
- **Tests:**
  - `test_readers.jl`: `get_output("c", "[1]")` on `single(Constant(SVector(:a, :b)))` is `:opaque_leaf`, at step `[1]` on `SVector{2,Symbol}`.
  - `test_descriptor.jl`: `kinds_model` gains `syms = Constant(SVector(:a, :b))`, its marker is asserted `opaque`, and the fixture's comment is updated.
- **Mutants:** X3a (readers arm reverted) RED in the testset at `test_readers.jl:213`. X3b (marker arm reverted) RED at `test_descriptor.jl:598`.

**F5.** In `src/leaves.jl` `_pin_hint`, a new arm fires when `_accepts(P, V, T, true)` holds, that is when the lift would admit the arrival if it could enter opaque leaves. That happens exactly when an opaque leaf the entry walks arrived built at `Float64`. The hint is then " — an opaque leaf the entry walks is stored whole and never lifted from `Float64`, so build it at the activation's scalar, or declare the port `Pinned` if it holds build-time data alone". Otherwise the old pin hint stands. No new field was needed.
- **Every raiser checked:**
  - The port raisers (build.jl:136 probe, store.jl:118 and 136 scatter) can take the new arm. "port" is right for each.
  - The state and `x_deriv` raisers (build.jl:1232/1249/1687/1705, leaves.jl:440/469) declare `Float64` or an `SArray` of `Float64` (`check_state_leaves`), which is never opaque. They keep the old hint, which `_accepts` at a wire still refuses for a `Dual` at `Float64`.
  - The integer-literal hint in `_pin` comes first, unchanged.
- **Tests** (`test_diagnostics.jl` rendering): the old hint at a pinned `Float64` with a `D8` arrival, and the new hint for `OffsetField{Float64}` against `OffsetField{D8}`, with no "remove its `Pinned`".
- **Mutant X5** RED at lines 1392 and 1395.

**F9.** In `src/diagnostics.jl` `:primitive`, at position `""` the message reads "declares Char, which is a primitive type — …". Below the top it reads "which holds `Char` at `2`", as before. The one raiser is `place!` (build.jl:399).
- **Test:** the full rendering for `declared = Char`, position `""`.
- **Mutant X9** RED at line 1375.

**Survivors.**
- **M17:** a `TapResolution :vector_tap` rendering on `Pose3` (a `FieldVector`, tap `y`) ends with the `.name` remedy. RED at `test_diagnostics.jl:1401`.
- **M20:** a `MissingProbeValue :wrong_type` rendering for `ComplexF64` names "`probe_value` method or `zero`". RED at line 1283.
- **M21:** `test_leaves.jl` asserts `!_opaque(MutableScaler)` and `unstorable_position(MutableScaler) == ("", MutableScaler)`. `test_build.jl` asserts that a root input of it is refused `:mutable` at position `""`.
  - RED at `test_leaves.jl:255`, which is the `!_opaque` assertion.
  - The placement refusal holds under M21 too, because `_unstorable_position` tests mutability before `_atom`. Only the `_opaque` assertion can turn this mutant red, which is why `_opaque` joins `test/imports.jl`.

**The diff's SHA-1 before and after the mutants:** `4aee853e8a5a8452ad0f53ab85093faa667a8708` both times. The script is `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix_probes/fx_mutants.py`, and its output is `fx_mutants.out` in the same folder.

## 3. Totals

- **Routed subset** (leaves build diagnostics readers descriptor linearize), gate flags: 3422 of 3422.
- **Gate** on Julia 1.13.3 (the floor), gate flags, `-t auto` (10 threads): 11697 of 11697, 10 min 54 s.
- **Arithmetic.** Master at `21f64677` reads 11677 on this machine, not 11675.
  - A `git archive` export of the base, since deleted, counted leaves 211, build 586, diagnostics 1157, readers 320 and descriptor 932.
  - That agrees with the review's 11661 at `6d9f7c47`, plus 12 in build and 4 in diagnostics from the walk-refusals commits `8f16d269` and `06c7b97d`.
  - My diff adds 20: leaves +6, build +6, diagnostics +6, readers +1, descriptor +1. 11677 + 20 = 11697.
  - Every other file matches the review's per-file counts. The 2 that separate 11675 from 11677 are not in this patch.
- **Dual sweep:** 158 covered, 63 skipped, 118 refused, unchanged.
- **Examples:** 344 of 344.

## 4. The patch

- `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix.patch`
- SHA-1 `4aee853e8a5a8452ad0f53ab85093faa667a8708`
- 11 files changed, 123 insertions(+), 14 deletions(-)
- `git apply --check -R` passes in the worktree.

## 5. The docs, as text

Line numbers are from `git show 21f64677:<file>`.

**spec.md:13218**, §13.9 table:
- Now: "| `T <: SArray` | `{"kind": "vector", "shape": […], "element": …}`, the element's marker recursing |"
- Replace with: "| `T <: SArray` the leaf walk opens | `{"kind": "vector", "shape": […], "element": …}`, the element's marker recursing |"

An `SArray` the walk stores whole then falls through to the "anything else" row. No new row is needed.

**spec.md:13231-13232**, the table's edges:
- Now: "an `SArray` whose size is a free parameter and an abstract `Enum` are opaque, having no shape and no instances to carry;"
- Replace with: "an `SArray` whose size is a free parameter and an abstract `Enum` are opaque, having no shape and no instances to carry; an `SArray` of elements that are not isbits is opaque, since the walk stores it whole ([D-507][d-507]);"

The sentence at 13226-13227 stays true as it is.

**spec.md:13856-13857**, §14.4:
- Now: "An index step needs an `SArray`, with one index or one per dimension, and a vector leaf thereby yields named scalars."
- Replace with: "An index step needs an `SArray` the leaf walk opens, with one index or one per dimension, and a vector leaf thereby yields named scalars."

Optionally, at 13861: "(a field handle, a `Symbol`, or an `SArray` of elements that are not isbits)".

**spec.md:16539**, Appendix C `ConformanceFailure`. This one is stale rather than false:
- Now: "The activation scalar rides for the pin hint."
- Replace with: "The activation scalar rides for the pin hint, which names a handle's two cures where an opaque leaf the entry walks arrived built at `Float64`."

No sentence of §8.2 or §9.5 becomes false. They state the hint only for a pinned leaf.

**code_map.md:541-544**, `src/descriptor.jl`:
- Now: "its `vector` row an `SArray` over `_static_shape`, any other static array falling to the `struct` row, as readers.jl's `resolve_leaf` reads it (D-433, D-507)."
- Replace with: "its `vector` row an `SArray` the walk opens, over `_static_shape`, one it stores whole opaque and any other static array falling to the `struct` row, as readers.jl's `resolve_leaf` reads it (D-433, D-507)."

**code_map.md:1246-1248**, `src/readers.jl`:
- Now: "an index step on an `SArray` alone and a `.name` step on any other isbits struct,"
- Replace with: "an index step on an `SArray` the walk opens alone and a `.name` step on any other isbits struct,"

**code_map.md:679-680**, `src/diagnostics.jl`:
- Now: "`IllegalPortType`'s `:primitive`, whose message names the type at the position it reads off leaves.jl's `unstorable_position` (§4.3, D-507)."
- Replace with: "`IllegalPortType`'s `:primitive`, whose message names the type below the top at the position it reads off leaves.jl's `unstorable_position` (§4.3, D-507)."

The code_map leaves.jl entry stays true as it is. Its F8 nit at line 859 is the coordinator's.

## 6. What I hand on

- **The master gate figure.** The base reads 11677 on this machine, so 11675 in the record is 2 low.
- **`Fields{V}` (library.jl:270)** accepts a function type or an opaque handle and publishes its fields as ports. It is outside the leaf walk and was left as built.
- **The store-field check (`assembly.jl:718`)** admits an isbits closure into `s` or `m` because the value is isbits. That is not a walk, and the store holds it whole. It is noted, not changed.
- **F4, F6, F7, F8** and the two older findings were not touched.
- **Files:**
  - Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix_notes.md`
  - Probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix_probes/`, holding `f01_probe`, `f02_render`, `subset1.log`, `gate.log`, `base_subset.log`, `fx_mutants.py`/`.out` and `examples.log`.
  - Nothing was committed, stashed or branched, and nothing under `design/` was edited.
