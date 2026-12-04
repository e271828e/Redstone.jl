# Prototyper's notes: condition entry (worktree `condition_entry`, base 138affff)

## Milestone 0, 2026-12-04: reading and first probes

- Baseline gate on an rsync copy of the untouched tip
  (`condition_entry_probes/baseline_tree`), log `condition_entry_probes/gate_baseline.log`.
- `p1_conversions.jl`: a foreign-tag `Dual` does not meet a ForwardDiff tag check.
  `convert(Dual{TagA}, ::Dual{TagB})` throws `MethodError(Float64, (b,))` from
  ForwardDiff's `convert(::Type{Dual}, ::Real)`, and the same inside an `SVector`.
  `convert(Float64, ::Dual)` throws `MethodError(Float64, (d,))` through Base's
  number fallback, not a `MethodError` of `convert` itself.
- `p2_leaf_types.jl`: `leaf_types` is NOT safe on any authored `V`. It throws
  `ArgumentError` on `DataType`, `Task`, a mutable struct with a `Union` field,
  `RefValue{Any}`, `Type{Float64}`; on `Vector{Dual}` it returns
  `[MemoryRef{Dual}, Int]`, so a `Dual` test over it misses a `Vector` of `Dual`s.
  Today's `_seeded_into_pinned` calls it on authored values at a seeded activation
  (latent raw `ArgumentError`).

## Milestone 1: the shape built (src)

- `conditions.jl`: `_conversion_target(P, D, V, T)` decides the step on types
  (`nothing` | `D` | `P`); `_carries(V, S)` is the `Dual` test (parameters at any
  depth, plus `leaf_types` only on a bits type); `_converted(target, entry, T)`
  replaces `_convert`: step 1 returns the value, steps 2/3 `convert(L, v)::L`;
  `_seeded_into_pinned` decided on types BEFORE `convert` (keeps the clause for a
  struct too); a `MethodError` of `convert` on the entry's own args is
  `:unconvertible`; any other throw is fail-fast `UserCodeFraming` through
  `_conversion_framing`. `Resolved.leaf_type` became `Resolved.target`.
  `Authored{P,L}` now has fields (path, store, field, face); `L === nothing` is
  step 1; the step-2/3 call holds the try/catch (placement (a)).
- `diagnostics.jl`: `UserCodeFraming` gains `store` and `field`; message arm
  `_conversion_frame` names the leaf, the type, and a clause for a `Dual` of
  another tag (cause a `MethodError` on a `Dual` the type does not hold).
- `linearize.jl`: `_embed` before the default operating point's write removed.
- Subset 1 (before tests): only the `Authored` type pin and the about pin failed.

## Milestone 2: tests written (not yet green)

- test_conditions.jl: fixtures `StrictPair`, `GuardedPair`, `MixedPair`,
  `HeldValue{V}`, `HeldStore{V}`, `held_world`, `held_homes`, `both_ways`,
  `held_landed`, `both_failures`, `ForeignTag`, `foreign_dual`, `zero_partials`;
  function `conditions_entry()` with 7 testsets.
- test_linearize.jl: the about pin flipped into its own testset (LeafPose,
  CountedPair count, StrictPair from SVector and Vector).
- test_trim.jl: one testset, SVector of Duals into CountedPair/StrictPair root
  input converges; GuardedPair refuses a later iterate as `UserCodeFraming`.
- test_diagnostics.jl: rendering of the conversion frame and the foreign-tag
  clause; one occurrence in the kind list.
- Mutant scripts in `condition_entry_probes/mutants/` (m1..m4), not yet run.
- Probes written, not yet run: p3_framing.jl (placement A vs B), p4_seeded_write.jl.

- Baseline gate at the untouched tip (copy): green, `Redstone | 11704 11704`, 13m07.6s, log `gate_baseline.log`.

## Milestone 3: subset green, framing placement measured

- Subset 3 (`conditions trim`): conditions 367/367, trim 341/341. Subset 2 had
  readers 321, linearize 200, build 594 green.
- p3_framing.log (worktree, Julia 1.13.3, BenchmarkTools):
  A (try inside `Authored`): steps 2+3 StrictPair 0 B 5.2 ns, `Authored` inlined
  (no invoke); trim step-1 plan 0 B 2.5 ns (no try on step 1); GuardedPair
  (constructor can throw) 0 B 15.0 ns, `_conversion_framing` invoked only on the
  catch arm. B (no try in `Authored`, one try around `apply!`): unframed 5.0 /
  5.3 ns; framed 10.5 / 10.6 ns; trim step-1 framed 7.0 ns vs 2.5 ns.
  Reading: A. 0 B both; A elides the try where the conversion cannot throw,
  costs ~5 ns per leaf that can; B costs ~5 ns every iteration, names no leaf,
  and frames only trim.
- p4 (seeded write, `@ballocated`, LinearizeDual scratch): statement embed+scatter
  2896 / 512 / 144 B vs scatter alone 0 / 0 / 0 B (LeafPose, CountedPair,
  Float64). Loop as `_linearize` runs it: embed 3536 / 736 / 192 B vs plain
  96 / 64 / 48 B. Whole default `linearize`: master 53344 / 49648 / 51984 B,
  worktree 49904 / 48976 / 51840 B. Logs p4_master.log, p4_worktree.log.

## Milestone 4: mutants (scripts and logs in condition_entry_probes/mutants/)

- M1 no step 1: red at test_conditions.jl:524 (`Authored{…,nothing}` pin) and :851
  (MixedPair, `:unconvertible`, no convert for `MixedPair{D8,D8}`).
- M2 step 2 at P: red at :880 (StrictPair from SVector framed: constructor
  missing at the Dual), :935/:945 (declared types), :988 (hot path), and
  test_linearize's about testset.
- M3 step 3 at D: red at :907 (`:unconvertible`, StrictPair{Float64} from Duals),
  :953, :976, :981, and test_trim.jl:1147.
- M4 specialized bakes step 1: red at :880 and :907 (`MethodError Float64(::Tuple)`
  on the specialized write), :953/:964, :981/:987/:988, test_trim.jl:1147.
- All reverted; diff of src/conditions.jl unchanged after (119 lines).

## Milestone 5: gate

- Gate in the worktree (exact command of code_rules.md): green, `Redstone | 11902
  11902`, 11m02.8s, log `gate_worktree.log`. Baseline 11704. Delta +198:
  conditions 188 → 367, trim 333 → 341, linearize 196 → 200, diagnostics
  1168 → 1175. precompile 1/1 green.
- State: done. The worktree's `git diff` is the patch (7 files).

## Milestone 6: the coordinator's four checks (user ruled R1, R2, R2b, R3, S1 stand)

- Check 1, p5_nested_dual.jl/log: Model at Dual{Outer, Dual{Inner,Float64,1}, 1}
  builds; an inner-tag Dual takes step 3 at u and x, both paths `===`, inner Dual
  kept (1.5, ∂ 2.0), outer partials zero.
- Checks 2 and 3: two testsets added before the hot-path testset in
  test_conditions.jl (Meters fixture added after `zero_partials`). Mutants
  m5 (InexactError arm), m6 (number-fallback arm), m7 (= M2) in mutants/,
  chained with subset_4 and gate_worktree_2 by run_s1.sh.
- Check 4: "S5" in the report's state line was a slip; intended S1, S2, S4.
- First chain (run_s1.sh): the Vector{Any} pin was wrong at :1024. For u the
  cause is StaticArrays' ErrorException "constructor ... is missing", for x a
  MethodError of Float64. Pin fixed. M5 red at :995/:989; M6 red at :1008 and at
  the foreign-tag testset :982/:979 (a foreign Dual into a Float64 leaf becomes
  :unconvertible). gate_worktree_2: 11942 pass, 2 fail (that pin only).
- Finding: for x, the Vector{Any} frame's cause is MethodError(Float64, (d,))
  with d the activation's own Dual, so `_conversion_frame`'s clause "a Dual of
  another tag or width" fires and misreads it. Shape unchanged, reported.
- Second chain run_s1_b.sh: subset_5, M7 rerun on the fixed pin, gate_worktree_3.
- subset_5: conditions 409/409. M7 on the fixed pin: red at :1021 (no throw, the
  hidden Duals convert at StrictPair{D8}) and errored at :1015. Reverted.
- gate_worktree_3: green, `Redstone | 11944 11944`, 11m51.6s. Patch: 7 files,
  477 insertions, 44 deletions. Done.

## Milestone 7: the clause reworded (coordinator's ruling)

- `_conversion_frame` branches on whether the target type holds any `Dual`:
  held → "of another tag or width than this type holds"; none → "carries a
  `Dual`, and this type holds none. A value whose type does not declare its
  `Dual`s, such as a `Vector{Any}`, converts as a constant, at the declared type".
- Pins in test_diagnostics.jl's rendering testset (`conversion_head`): foreign
  into D8, foreign into Float64, hidden D8 into SVector{2,Float64}, no clause for
  a non-Dual culprit and for a Dual the type holds.
- Mutants w1 (branch swapped), w2 (test fires on any Dual), w3 (old wording),
  runner run_w.sh, then gate_worktree_4.
