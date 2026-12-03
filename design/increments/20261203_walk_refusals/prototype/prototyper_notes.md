# Prototyper notes: placement refuses what the leaf walk cannot rebuild

Worktree `walk_refusals`, cut at `8f757f2b` on 2026-12-03.

## Milestone 1 — the seams probed at the tip (8f757f2b), before any edit

Probes in `../walk_refusals_probes/`, each `.jl` with its `.out`.

- w01_arms: hasmethod(P, argtypes) per arm. Struct arm: a true witness
  (Q4 false, WR{Float64} and WR{Dual} false, Plain/Complex true). Tuple arm:
  hasmethod is false yet the literal always builds, so no witness applies.
  NamedTuple arm: the one-tuple call always builds. Static-array arm:
  hasmethod is vacuous, StaticArrays' catch-all `(::Type{SA})(x...)` reaches
  every static array; SizedVector over a Vector rebuilds (allocating).
  w01b: a FieldVector with only `T()` reaches the catch-all, which throws
  StaticArrays' own ErrorException "The constructor for Unit3(...) is
  missing!" (no overflow). Char: not an atom, primitive, `Char()` has no
  method; WithChar has a positional method, its Char field fails.
  `Nothing()` and an empty struct rebuild.
- w03_vararg: Vec3{T} and Flat3 (D-505's idiom) reach the default positional
  method at Float64 and at the Dual: hasmethod is a true witness. Splat3, a
  vararg inner method as the only constructor, reaches the vararg method and
  builds. Narrow3 (positional at Float64 only, vararg forwarding on the
  concrete type): hasmethod true at the Dual, the call overflows the stack
  (child process). Refusing a reached vararg method would refuse Splat3.
- w02_retype_site: the full mutability test cannot sit in retype's
  recursion, `mutable_position(Tuple{2})` throws MethodError. At the entry
  (retype_entry) it fixes the four SZ cases; the storage read at every node
  of the recursion fixes them too and makes `retype(ProbeDual, SZ) == SZ`.
  `fieldtypes(StaticVector{3,Float64})` throws: the storage read needs a
  concreteness guard.
- w04_cases.tip.out: every table type at each site at the tip. New raw
  throws found: Pinned{Angle{Float64}} root input and a discrete consumer's
  Angle root input (Angle{T<:AbstractFloat}) at the Dual in
  `_root_input_cell`; Pinned{TB} into an abstract walking entry
  (AbstractTable{Float64}) in `_accepts_wire`'s abstract arm at the marker;
  a failed build's carried structure in `pinning_consumers`. FloatCtor
  (positional constructor at Float64 alone): raw MethodError out of the
  stage probes' `_embed` at the Dual, stage 1 before `cell_layout`.
- `ismutabletype(BigInt)` is true on 1.13.3: the comment naming BigInt holds.

## Milestone 2 — readings taken, before the edit

- Change 1: `rebuild_position(P)` in leaves.jl, mirrors `_reconstruct_expr`'s
  order (static array, atom, struct). Asks at the struct arm only. A
  primitive non-atom node (Char) reports `:no_leaves` with its position; a
  struct whose call on its fields has no method reports `:no_constructor`.
  Placed in `place!` after the top-level `:no_leaves`.
- Change 2: `_stored_mutable(P)` (mutable, or a concrete static array with
  a mutable field), shared by `_mutable_position` and `retype`.
- Change 3: retype pins a stored-mutable type (reading B, w02). The bound
  refusal `:scalar_bound` is raised in assembly.jl's per-entry walk check,
  continuous tier, unpinned entries, by `_walked_type(Marker, P) === nothing`.
  `_walked_type` (retype or nothing on TypeError) also used by
  `_root_input_cell` (nothing -> P_F), `pinning_consumers` (nothing -> the
  concrete entries pin), linearize's `:u` tap, `_accepts_wire`'s abstract arm.
- `_activate` runs `cell_layout` before `probe_stage1`, so the Dual-only
  constructor gap is placement's refusal at a stage-1 port too.
- Baseline gate at 8f757f2b in the worktree: 11602/11602, 15m03s. Dual sweep: 158 covered, 63 skipped, 118 refused at nominal, in 34.6 s

## Milestone 3 — src edits in (leaves, build, assembly, linearize, diagnostics)
- w04_cases.out: every table type refused as designed; Pinned{Angle} root and discrete Angle root build with their pinning consumer; Pinned{TB} into AbstractTable{Float64} is WalkingFaceAtFrozenEntry; carried structures read without a raw throw. FloatCtor root input moves from the lift's UserCodeFraming to :no_constructor at the Dual placement.
- subset1 (old tests, new src): test_descriptor's `kinds_model` closure `let k = 2.0; x -> k*x end` is refused as :no_constructor. w05_closure: at the tip that closure port builds and dies at the first gather (StepError{MethodError}); a String-capturing closure is opaque and runs. Fixture changed to capture a Vector. Seam reported (function-valued signals with isbits captures).
- ZeroArgOnly (R6's Tuple-clause raiser) is now :no_constructor at "1"; replaced by `Stamped`, whose constructor refuses its own override's value, which keeps the Tuple clause raised.

## Milestone 4 — the ruling withdraws change 1 (coordinator, relaying the user)
- Saved the full diff first: `../walk_refusals_probes/with_change1.patch` (662 lines).
- Removed: `rebuild_position`, its `place!` arm, `:no_constructor`, the positional `:no_leaves` arm, the `_activate` reorder (it served change 1 alone), their tests, imports and fixtures (NoPositional, NameOnly, ScalarOnly, HoldsChar, EmitsFirst). Restored to the tip: `ZeroArgOnly` and its pin, `kinds_model`'s closure.
- Kept: change 2 (`_stored_mutable`), change 3 (`_walked_type`, `:scalar_bound` at the walk, the root-input, pinning, linearize and `_accepts_wire` sites).
- Changes 2 and 3 do not lean on change 1: no shared helper or call.
- Change 1's probes kept for the other increment: w01_arms, w01b_fieldvector_child, w03_vararg, w05_closure.
- subset3 (routed + readers conditions trim linearize, changes 2 and 3 alone): 4594/4594, Dual sweep 158/63/118 unchanged.
- w08_linearize: a Pinned bounded FieldVector root input as a `u` tap: tip raw TypeError in `_seeded_tap`; prototype `:unseedable` naming its consumer. Pinned in test_linearize (BoundedPair, Decaying{P}).

## Milestone 5 — mutants (mutants.py, mutants.out), each red, M0 the unmutated run green
- M1 `_stored_mutable` -> `ismutabletype(P)`: red (leaves, build)
- M2 `_mutable_position` reads `ismutabletype` again: red
- M3 `retype` reads `!ismutabletype` again: red
- M4 drop `isconcretetype(P)` from `_stored_mutable`: red (leaves, StaticVector retype)
- M5 `_walked_type` rethrows the TypeError: red
- M6 `_accepts_wire` admits a producer with no walked type: red
- M7 the walk's `:scalar_bound` branch removed: red
- M8 the walk's test drops `!_is_marker(P)`: red
- M9 the walk's test drops `tier === CONTINUOUS`: red
- M10 `_root_input_cell` calls `retype`: red
- M11 `pinning_consumers` counts no consumer where no type walks: red (build, linearize)
- M12 `pinning_consumers` calls `retype`: red
- M13 linearize's `u` tap calls `retype`: red
- M14 the `:scalar_bound` message arm removed: red (diagnostics)
- Gate on the prototype (changes 2 and 3): 11643/11643, 11m46s; Dual sweep 158/63/118.
- Examples on the prototype: 344/344.

## Milestone 6 — measurements (changes 2 and 3 alone)
- w06_cost.out, (Float64, ProbeDual): flight_modes, 33 components, warm build 9.4 ms best of 5; mutable_position as built (change 2 inside) 9.3 μs over 158 placed cells (the record's tip figure 10.7 μs); the walk's `_walked_type(Marker, P)` test 6.7 μs over 46 continuous entries. Fleet of ten, 330 components: warm build 648 ms; change 2's walk 94.5 μs over 1580 cells (record's tip 100 μs); change 3's test 67.6 μs over 460 entries, about 0.01%.
- w06_w07.out, first build of a fresh process through `build` with `--startup-file=no`, Longitudinal() at (Float64, ProbeDual), three runs each: prototype 1.128, 1.129, 1.131 s; tip 1.124, 1.127, 1.123 s; +4 ms, 0.4%.
- Nothing added at run time: the gate's allocation testsets (test_continuous gate 1, test_localization gate 3 and the frame loop's, test_conditions' apply!) pass.
- Final patch: ../walk_refusals_probes/walk_refusals.patch.

## Milestone 7 — the two ruled messages
- `:scalar_bound` names the widening cure beside `Pinned`; `WalkingFaceAtFrozenEntry` takes an arm for a pinned producer no type walks from at an abstract walking entry, read off the payload (no field). Rendered from builds: w10_messages.out. Mutants M15 (arm removed) and M16 (widening clause removed) red: mutants2.out.
- subset4 (routed + readers conditions trim linearize): 4597 of 4597, Dual sweep 158/63/118; patch refreshed (490 lines).

## Rebase (successor) — worktree `walk_refusals_rebased`, cut at `cba55e42` on 2026-12-03
- Applied `walk_refusals.patch` with `git apply -3`. One conflict, `src/build.jl`, `_root_input_cell`'s first lines: master's new signature (consumer types passed in) kept, the prototype's `_walked_type` call and early return taken; the generator master removed stays removed. `src/assembly.jl` and `test/test_build.jl` applied cleanly over `f627fd31`. `pinning_consumers` applied cleanly.
- `:scalar_bound` message cites `(§8.2, D-263, D-506)`. The `WalkingFaceAtFrozenEntry` new arm cites no decision, so it takes none. No rendering assertion pins a citation.
- `code_map.md` entries in (assembly, build, diagnostics, leaves; D-506 on four Spec lists). `check_refs` and `check_rows` clean.
- r_subset1 (routed + readers conditions trim linearize, sandbox flags): 4597 of 4597; Dual sweep 158/63/118.
- r_mutants.py: mutants.py with the worktree path changed; every anchor matches once on the rebased tree, none re-anchored.
- r_mutants.out: M0 green; M1 to M16 all red, the same failure counts as the predecessor's runs. Tree checked unmutated after.
- r_gate.log (sandbox flags): 11645 of 11645, 10m51s; Dual sweep 158/63/118.
- Final patch written: ../walk_refusals_probes/walk_refusals_rebased.patch (598 lines, 11 files with design/code_map.md); `git apply --check -R` in the worktree and a forward `--cached --check` on a temporary index read from cba55e42 both pass.
- r_examples.log: 344 of 344.
- r_w06_cost.out (a copy of w06, no path change), (Float64, ProbeDual): flight_modes warm build 8.5 ms, mutable_position 9.8 μs over 158 cells, the walk test 5.9 μs over 46 entries (0.07%). Fleet of ten: warm build 117.1 ms (648 ms before 78d5d742), mutable_position 97.9 μs over 1580 cells, the walk test 59.5 μs over 460 entries (0.05%, where D-506's rationale says about 0.01%).
- Handed back to the coordinator. Open: D-506's measured figure; D-506 absent from the docstring citations of `IllegalPortType` and `WalkingFaceAtFrozenEntry`.
- Coordinator's ruling: D-506 added to the docstring lines of `IllegalPortType` and `WalkingFaceAtFrozenEntry`; the new message arm keeps `(§6.1, §8.2)`; the log's figure is the coordinator's. r_subset2 (diagnostics show, sandbox flags) run, patch refreshed and checked forward at cba55e42.
