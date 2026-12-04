# Condition-entry prototype: report

Worktree: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry`. Its uncommitted `git diff` is the patch. It touches 7 files: `src/conditions.jl`, `src/diagnostics.jl`, `src/linearize.jl`, `test/test_conditions.jl`, `test/test_diagnostics.jl`, `test/test_linearize.jl` and `test/test_trim.jl`. Nothing under `design/` was touched, and nothing was committed, staged or stashed. Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_notes.md`. Probes and logs: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_probes/`.

## 1. State

Done. The gate is green at 11902 assertions, against 11704 at the untouched tip. Nothing is handed on. Section 4 has no conflict to report, but section 3 has four seams the coordinator should put to the user: S1, S2, S4 and S5.

## 2. Acceptance list

The suite has four homes: root input, state field `x`, mode field `m` and discrete field `s`. Fixtures (test_conditions.jl): `held_world(v, x)`, `held_homes`, and `both_ways`. `both_ways` applies one tree on fresh models by the dynamic walk (`resolve_condition` + `apply!`, the walk `init!` and `about` run) and by `compile_plan` + specialized `apply!`. Each test asserts both results are `===`.

A state leaf cannot hold a struct: the build refuses `LeafPose` and `FieldVector` state fields as `IllegalStateLeaf :wrapper` (§7.1). So the struct cases cover `u`, `m` and `s`. The state field takes `SVector`, `Vector`, `Tuple`, `Int` and `Dual` values instead.

- **The `about` pin flips.** Pass. `test/test_linearize.jl:498` holds the new testset: a constant `LeafPose` under `about` linearizes (ẋ₀ = 0.75, A = −1). The old refusal at :497–499 is removed.
- **A constant `CountedPair` gives `DUAL_CONSTRUCTIONS[] == 0`.** Pass. Under `about`: test_linearize.jl:498. On both paths, on all four homes at `D8` (state from an `SVector`): `test_conditions.jl:851`.
- **An `SVector{2,Dual}` into a `FieldVector` root input in trim is accepted through step 3.** Pass. `test_trim.jl:1147`: `CountedPair` and `StrictPair` root inputs converge to a = 1. Both paths at `D8`, with `SVector` and `Vector` of `Dual`s, for the root input and the state: `test_conditions.jl:907`.
- **A `Strict`-style type takes a constant `SVector` under `about` through step 2.** Pass. Under `about` with an `SVector` and a `Vector`: test_linearize.jl:498. Both paths, all four homes, the state from a `Vector` and a `Tuple`: test_conditions.jl:880. Fixture `StrictPair{T}`, whose constructor is typed `(a::T, b::T)`.
- **A `Vector` into a `FieldVector` root input under `about` reaches step 2 without the step's test throwing.** Pass. test_linearize.jl:498 (`StrictPair`), and test_conditions.jl:880 (`CountedPair`, all homes, no `Dual` construction). A `Vector{Dual}` reaches step 3: test_conditions.jl:907.
- **An `Int` literal converts at a `Float64` leaf and at a `Dual` leaf.** Pass. test_conditions.jl:880, at `Float64` and `D8`, all four homes. The frozen `m` and `s` fields at `D8` are the `Float64` leaves.
- **A `Dual` of a foreign tag is refused with a clear message.** Pass. Payload: test_conditions.jl:971, both paths, four homes, `UserCodeFraming` with `fn == "convert"` and a `MethodError` cause. Message clause: `test_diagnostics.jl:1360`ff. See reading R2b.
- **A missing `convert` method is `:unconvertible`.** Pass. test_conditions.jl:926: an `SVector` into `LeafPose` and a `Symbol` into the state, collected, both paths.
- **A throw inside a conversion is `UserCodeFraming`.**
  - At resolution: test_conditions.jl:926, from `GuardedPair`'s validating constructor and a state `Vector` of the wrong length (`DimensionMismatch`).
  - On a later value in the specialized `apply!`: test_conditions.jl:953, at `D8` and `Float64`, for `u`, `x`, `m` and `s`.
  - On a later trim iteration: test_trim.jl:1147. `GuardedPair` takes the guess and refuses the step toward a = −1.
- **The specialized `apply!` stays at 0 B with the framing in place.** Pass.
  - New pin test_conditions.jl:981: step 3 at the root input and step 2 at the state, at `D8`, 0 B.
  - Existing pins stay green: test_conditions.jl:526 and :536, test_trim.jl:973 (`apply!`) and the AllocProbe pin on a whole `eval!`.
- **The precompile workload is green.** The gate's `precompile` testset passes, 1/1.
- **With `_embed` gone at the default operating point:**
  - `LeafPose` linearizes and `CountedPair` gives 0: the existing testset at test_linearize.jl:478 stays green.
  - The seeded write allocates less than on master (section 6).
- **Mutants.** All four red (section 7).

## 3. Readings

**R1. Where the hot path's framing sits.**
- Reading taken: inside `Authored`'s call, a `try` around `convert(L, value)::L` for steps 2 and 3. Step 1's method has no `try`. The catch rethrows what `_passes_frame` passes, and otherwise throws `_conversion_framing` (`@noinline`), naming the leaf.
- Rejected alternative: one `try` around `apply!` at trim's hosting boundary. It costs a handler on every iteration, step-1-only plans included (2.5 → 7.0 ns). It cannot name the leaf. It frames trim alone, not every caller of `compile_plan`.
- Probe: `condition_entry_probes/p3_framing.jl`, log `p3_framing.log`, Julia 1.13.3, `@ballocated` / `@belapsed`, with `code_typed` for un-inlined calls. Every variant is 0 B.
  - A, framing inside `Authored`: `StrictPair` steps 2+3 take 5.2 ns, with `Authored` inlined. Julia drops the `try` because the conversion cannot throw.
  - A, `GuardedPair`, whose constructor can throw: 15.0 ns. `_conversion_framing` is invoked only on the catch arm.
  - A, trim's step-1 plan: 2.5 ns.
  - B, framing at trim's boundary: unframed 5.0 / 5.3 ns, framed 10.5 / 10.6 ns, trim's step-1 plan framed 7.0 ns.
- Hunks under the alternative: `Authored`'s second method loses its `try` (conversions.jl). `trim.jl`'s `eval!` wraps `apply!`. The frame there could name no leaf, so `Authored`'s fields and the `store`/`field` fields on `UserCodeFraming` lose their hot-path use.

**R2. The test for a `Dual` leaf.**
- Reading taken: `_carries(V, S)`. It holds when `V <: S`, or when any `DataType` parameter carries `S` at any depth, or, for a bits type only, when one of `leaf_types(V)` is `<: S`. Step 2 vs 3 asks `_carries(V, ForwardDiff.Dual)`, so a `Dual` of any tag goes to step 3. `_seeded_into_pinned` now asks `_carries(V, T)`.
- Rejected alternative: `leaf_types(V)`, which the record asked to confirm. It is not safe on any authored `V`. It throws `ArgumentError` on `DataType`, `Task`, `Type{Float64}`, `RefValue{Any}` and a mutable struct with a `Union` field. On `Vector{Dual}` it returns `[MemoryRef{Dual}, Int]`, so it misses the `Dual`s. Today's `_seeded_into_pinned` calls it on authored values at a seeded activation, so a type authored as a value there raises a raw `ArgumentError`. That latent bug on master is fixed by this change.
- Probes: `p2_leaf_types.jl` (output in the notes) and `p1_conversions.jl`.
- Hunks under the alternative: `_carries` and both of its call sites.

**R2b. The foreign tag (a finding).** ForwardDiff has no tag check in `convert`. `convert(Dual{A}, ::Dual{B})` throws `MethodError(Float64, (b,))` from ForwardDiff's `convert(::Type{Dual}, ::Real)`, and the same happens inside an `SVector` (p1). The record's "ForwardDiff's tag check speaks" does not hold.
- Reading taken: let `convert` run. The throw is from inside the conversion, so it is framed. `UserCodeFraming`'s message adds a clause when the cause is a `MethodError` on a `Dual` that the target type does not hold.
- Rejected alternative: refuse a non-`T` `Dual` on types before converting. That would refuse a legitimate inner-tag `Dual` at a nested-`Dual` activation, which `_embeds_float64` admits and ForwardDiff converts.
- Hunks under the alternative: `_conversion_target`/`_converted` gain a type refusal, and the message clause goes.

**R3. The diagnostics.**
- `:unconvertible` keeps its message.
- `_seeded_into_pinned` still fires, now decided on types before any `convert` runs. Without that, the activation's `Dual` into a frozen struct field throws `MethodError(Float64, …)` deep inside StaticArrays. That would be framed and lose the clause, which already fired for a struct on master. Test: test_conditions.jl:907, for `m` and `s`.
- A conversion's frame is `UserCodeFraming(fn = "convert", path, store, field, face, inner = target, cause)`. It is thrown fail-fast at resolution, as `cell_layout` throws its frame.
- Rejected alternative: collect the frame with the condition's other violations. A user-code throw is not a violation of the condition.
- Hunks under the alternative: the `throw` in `_converted` becomes a `push!` into `diags`.

**Other seams met (for the user):**
- **S1.** "A `MethodError` of `convert` on the entry's own arguments" is implemented literally: `err.f === convert && err.args === (L, v)`. Base's number fallback forwards `convert(L, v)` to `L(v)`, so a missing constructor there is framed, not `:unconvertible`. `convert(Int, 1.5)` throws `InexactError`, which master read as `:unconvertible` and this patch frames as the owner's code. No existing test covers either case. Alternative: add an arm for `err.f === L && err.args === (v,)`, and or `InexactError`, in `_converted`'s catch.
- **S2.** On the specialized path, a framed throw happens inside the writes, so earlier writes stand. Trim's scratch is discarded, so nothing leaks there. I added one sentence to `apply!`'s docstring saying this.
- **S3.** The state store cannot hold structs (§7.1). The record's "a field of a discrete store" and "state field" items therefore differ: struct conversions reach `u`, `m` and `s`, and the state takes `SVector`, `Vector`, `Tuple`, scalars and `Dual`s.
- **S4.** Step 1 is observable only where it differs from step 2's identity conversion. That is a value mixing a constant and the activation's `Dual` in a struct with no `convert`: `MixedPair{Float64,D8}` into `MixedPair{D8,D8}` lifts. Master refuses it, and so would the rule without step 1. For a constant of exactly the declared type, step 2's `convert(D, v::D)` is Base's identity, so steps 1 and 2 coincide in effect.

## 4. Conflicts with a ruling

None. U1 to U7 are built as ruled. The pinned-`Dual` type refusal in R3 is the existing §14.3 clause, moved ahead of `convert`. It is not a fourth step, but the user may want to see it named.

## 5. The shape built

`src/conditions.jl`:
- `_resolve_entries`: takes `nominal = activation(build, Float64)` for `D`. For a root input, `D` is the nominal port type. For `x`, `D` is the nominal decl's field type. For `s` and `m`, `D = P`. It calls `_conversion_target` and `_converted`, and `Resolved` stores the step.
- `_conversion_target(P, D, V, T)` (new): returns `nothing` if `_accepts(P, V, T)`, else `P` if `_carries(V, Dual)`, else `D`.
- `_carries(V, S)` (new): the `Dual` test from R2.
- `_converted(target, entry, T)` replaces `_convert`. With `nothing` it returns the value as written. With a type it applies the pinned refusal on types, then `convert(L, v)::L`. A `MethodError` of `convert` on the entry's own arguments returns `(false, nothing)`. Anything else that is not passed by `_passes_frame` is thrown as a `UserCodeFraming`.
- `_conversion_framing` (new, `@noinline`): builds the `DiagnosticError(UserCodeFraming)` for both paths.
- `_seeded_into_pinned`: `T in leaf_types(V)` becomes `_carries(V, T)`.
- `Resolved.leaf_type` is renamed `Resolved.target`. Its docstring now says both paths take one step.
- `Authored{P,L}`: `L` is the baked step, `nothing` or the target type. It gains the fields `path`, `store`, `field` and `face`, plus a constructor from a `CEntry`. Step 1 is the method `(::Authored{P,nothing})` with no conversion. Steps 2 and 3 hold the framed `try`.
- `compile_plan` bakes `Authored{entry.position, survivor.target}(entry)` for inputs, the state and stores. Both paths take the step from the one resolution.
- The `Authored` docstring is rewritten. The "Both of §14.3's cases are this one call" paragraph is gone. The specialized `apply!` docstring gains one sentence (S2).

`src/diagnostics.jl`:
- `UserCodeFraming` gains `store` and `field`, defaulting to `nothing`.
- The `face` and `inner` comments now cover a condition's frame.
- `message` dispatches to the new `_conversion_frame` when `store !== nothing`. It names the leaf and the type, with the foreign-`Dual` clause from R2b.

`src/linearize.jl`: the `_embed` before the default operating point's `scatter_cell!` is removed. The comment now says the write lifts the value. `_embed` stays in `build.jl` for the probe.

## 6. Measurements

- **Specialized `apply!` with the framing in place: 0 B.** Measured with `@ballocated`: suite pin test_conditions.jl:981 (steps 2+3 at `D8`), the existing pins, and p3 (`GuardedPair`, which keeps its `try`: 0 B, 15.0 ns).
- **The seeded write at the default operating point.** Probe `p4_seeded_write.jl`, logs `p4_master.log` (an rsync copy of the tip at `condition_entry_probes/baseline_tree`) and `p4_worktree.log`. `@ballocated` on the `LinearizeDual` scratch, for the `LeafPose`, `CountedPair` and `Float64` root inputs in that order.

  | What was measured | Master (`_embed` + scatter) | Worktree (scatter alone) |
  |---|---|---|
  | The statement | 2896 / 512 / 144 B | 0 / 0 / 0 B |
  | The loop as `_linearize` runs it | 3536 / 736 / 192 B | 96 / 64 / 48 B |
  | Whole default `linearize` | 53344 / 49648 / 51984 B | 49904 / 48976 / 51840 B |

- **Precompile workload:** green in the gate's `precompile` testset (1/1).

## 7. Mutants

Scripts are in `condition_entry_probes/mutants/` as `mN.sh apply|revert`. The runner is `run_all.sh`, and each mutant has a `.log` and a `.run.log`. Each ran `conditions linearize trim`. All four were reverted, and the reverted lines were checked.

| Mutant | Script | Red tests | Failure seen |
|---|---|---|---|
| M1: no step 1 (`false ? nothing :`) | `m1_no_step1.sh` | test_conditions.jl:524 (the `Authored{…,nothing}` pin) and :851 | `ConditionResolution :unconvertible`: `MixedPair{D8,D8}` from `MixedPair{Float64,D8}` |
| M2: step 2 at `P` | `m2_step2_at_cell.sh` | :880, :935/:945, :988, and test_linearize.jl:498 | `UserCodeFraming`: `convert` to `StrictPair{Dual…}` threw; declared types changed |
| M3: step 3 at `D` | `m3_step3_at_declared.sh` | :907, :953, :976, :981, and test_trim.jl:1147 | `:unconvertible`: `StrictPair{Float64}` from a `Vector` of `Dual`s |
| M4: specialized path bakes step 1 | `m4_specialized_step1.sh` | :880, :907, :953/:964, :981/:987/:988, and test_trim.jl:1147 | `MethodError: no method matching Float64(::Tuple{…})` on the specialized write |

## 8. The gate

- Command: `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl`
- Result: pass. Worktree `Redstone | 11902 11902`, 11m02.8s, log `condition_entry_probes/gate_worktree.log`.
- Untouched tip: `11704 11704`, 13m07.6s, log `condition_entry_probes/gate_baseline.log`, run on the rsync copy.
- Delta +198: conditions 188 → 367, trim 333 → 341, linearize 196 → 200, diagnostics 1168 → 1175. Every other file is unchanged.

## 9. Bookkeeping facts for the coordinator

- **Code map, `src/conditions.jl`.** Add:
  - the one converter and its three steps, decided on types by `_conversion_target`;
  - the `Dual` test `_carries`;
  - `_converted`, which replaces `_convert`: the pinned refusal on types, `:unconvertible` for a missing `convert` on the entry's own arguments, and any other throw framed fail-fast as `UserCodeFraming` `fn = "convert"`;
  - `_conversion_framing`, shared by resolution and `Authored`;
  - `Authored{P,L}` with `L` the baked step and fields naming the leaf.
- **Code map, `src/linearize.jl`.** The entry that says "each root input's checkpoint value enters the seeded half through build.jl's `_embed`" must now say the value is written as it stands and the scatter lifts it.
- **Code map, `src/build.jl`.** The `_embed` entry's "linearize.jl's default operating point lifts each root input through it (§14.10, D-507)" no longer holds. `_embed` serves the probe and `cell_layout` alone.
- **`src/diagnostics.jl` and Appendix C.** `UserCodeFraming` gains the payload fields `store` and `field` and a third frame, a condition's conversion. No new kind.
- **Fixtures, all in test_conditions.jl's new section "a condition's entry":** `StrictPair{T}`, `GuardedPair{T}`, `MixedPair{A,B}`, `HeldValue{V,X}`, `HeldStore{V}`, `held_world`, `held_homes`, `both_ways`, `held_landed`/`held_home`, `both_failures`, `ForeignTag`, `foreign_dual`, `d8_seed` and `zero_partials`. The components are parametric `UnionAll`s, so the `Dual` sweep's skipped count is unchanged at 63.
- **The record's section 6 misses:**
  - §14.3's spec text still says the default operating point embeds "through the type's `convert` at the seeded scalar". D-507 already made that stale, and this patch makes it more so.
  - Appendix C, or the `UserCodeFraming` row, should name the conversion frame.
  - The log's Rejected list could add the two framing placements (R1), `leaf_types` as the `Dual` test (R2), and a type refusal of foreign `Dual`s (R2b).
  - S1 (`InexactError` and the number fallback now framed) is a behavior change the log should state if the user keeps it.

## 10. Out of scope, and what I could not show

- Left alone: the whole-store `convert` of `s` and `m` (`src/conditions.jl`, `resolve_condition`'s overlay and `StoreWrite`), `stage!`'s `convert`, and a seed inside a struct.
- "A struct in a state field" cannot be shown: §7.1 refuses it at build.
- Not tested: a `Dual` of a foreign tag at a nested-`Dual` activation (R2b's alternative). The reading rests on ForwardDiff's documented embedding, not on a probe.
