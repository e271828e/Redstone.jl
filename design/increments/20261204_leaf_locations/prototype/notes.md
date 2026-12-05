# Prototyper's notes: an address resolves to a location

Worktree `leaf_locations`, detached at `e612ce53`. Probes and logs in
`leaf_locations_probes/`.

## M0, 2026-12-05: reading done, baseline gate launched

- Baseline gate runs in `leaf_locations_probes/baseline_tree` (a `git archive`
  of `e612ce53` minus `design/`, with the root Manifest), log
  `leaf_locations_probes/gate_baseline.log`.
- Shape chosen to try first: the candidate. The location of a sub-value is a
  `CellAddr{Q,Kq}`; one function `_location` in readers.jl, two methods: a
  cell address (per-eltype counts of leaves laid out before) and a flat-buffer
  offset (all leaves before). The chain leaves `StateRead`, `DerivRead` and
  `CellRead`; `StoreRead` keeps it.
- A state field cannot be a tuple: `check_state_leaves` (assembly.jl:672)
  refuses any field not Float64 or SArray of Float64 as `IllegalStateLeaf`.

## M1: the shape built (first pass)

- readers.jl: `resolve_leaf` takes a tuple's index step (one index, within its
  length); `_location` (cell method → sub-address `CellAddr{Q,Kq}`; flat
  method → `(Q, offset)`) over `_leaves_before`; `StateRead{P}`,
  `DerivRead{P}`, `CellRead{A}` lose the chain; `_state_location` serves
  GetState, GetDeriv and conditions.jl's `x` entry (replaces `_leaf_offset`);
  by hand, `_home_value` returns the value at the location, a store's chain
  walked inside it; `_entry_chain` and `_resolved_type` gone.
- linearize.jl: `_site_key(:u)` is the location; `_check_seedable` checks the
  nominal leaf (vector tap, other real); `_seeded_tap(:u)` pins first, then
  locates at the seeded activation and refuses a leaf whose slot is not `T`
  via `_fixed_part` (step into the first part that keeps its type, or the root
  type); `_seed_site!` for a root input is `scatter_cell!` on the location;
  `_linear_index` gone.
- leaves.jl: `_named_parts` spells a tuple's positions `[i]` (leaf_names and
  unstorable_position).
- diagnostics.jl: `:not_indexable`/`:index_arity` text for tuples; the
  `:unseedable` clauses (fixed part with step, whole root type, other real);
  `_vector_tap_remedy` loses the seeded-struct arm.
- sim.jl `_column` eltype off the location.
- The meet witness stays: no-walked-type with no pinning is unreachable (every
  concrete consumer of such a root input is Pinned or discrete, since an
  unpinned walked entry is `:scalar_bound`; build.jl:931-960).
- p01 probe: location agrees with whole-gather-and-walk on 5 types incl. mixed
  eltypes, nested tuples, zero-leaf sub-value.
- run1 (old tests): only the two expected flips failed (test_linearize 466,
  568).
- Tests added: test_readers (agreement property, tuple/NamedTuple reads,
  locations + no whole gather compiled), test_linearize (any depth, one slot no
  constructor, normalizing identity both orders, fixed/other-real/vector
  refusals, pinned FieldVector by field, duplicate by location), test_leaves
  (tuple names), test_build (position `[2]`, `[2][2]`), test_log (`_column`
  counts), test_diagnostics (new clauses).
- Trim: decisions enter through `problem.condition(decisions)` and `apply!`
  (trim.jl:682-683), never `_seed_site!`; its reads go through the compiled
  reader, now at locations. trim.jl unchanged.

## M2: mutants prepared, readings drafted

- Mutant patches in `leaf_locations_probes/mutants/` (`make.py` builds them as
  unified diffs against the current tree; apply `patch -p0`, revert
  `patch -R -p0`). Never git checkout: it would drop the increment's diff.
- Position spellers (reading 13): `leaf_names` (nonfinite sweep's leaf,
  model.jl:991; `_walking_leaf` build.jl:983 → WalkingFaceAtFrozenEntry.leaf),
  `unstorable_position` (IllegalPortType.position and its message,
  diagnostics.jl:976-981). All go through `_named_parts`, now `[i]` for a
  tuple. Descriptor `_struct_fields` keeps "1","2" (D-433 rules it; the
  descriptor lists fields, not addresses): left alone, a reading for the user.
  ConditionShapeDrift's position already prints by `_step_string`.
- Probes ready: p05_latency.jl (fresh process, label arg), p06_seed_alloc.jl.

## M3: routed run, coordinator's context warning (352k)

- run2 (readers conditions trim linearize leaves diagnostics build log
  descriptor): 4538 passed, 3 errored, all test-side (TripleReader lacked
  `x_init = nothing`; `mi.specTypes` can be a UnionAll). Fixed; run3
  (readers linearize) launched.
- Remaining, in order: run3 → gate in the worktree (background, log
  `gate_proto.log`) while mutants run in a copy `mutant_tree` → p06 seed
  allocations (both trees) → p05 latency (both trees, fresh processes) →
  report. Baseline gate log: `gate_baseline.log`.
- Baseline gate at e612ce53: 12023 of 12023, 12m46.8s (`gate_baseline.log`).
- run3 (readers linearize) after the fixes: 680 of 680.
- Gate launched in the worktree (`gate_proto.log`); mutants rerun in
  `mutant_tree` after resyncing src/test (first mutant run was killed: its copy
  predated the test fixes). Results: `mutants/results.log`.
- Mutants: M1 red (agreement testset, test_readers), M3 red (fixed-leaf
  testset), M4 red (agreement + tuple testsets), M5 red (matrix root input and
  duplicate testsets), M6 red (location testset: entry identity 323/324 and the
  no-whole-gather pin 337; test_log 294 error is the mutant's own `_column`
  artifact). M2's first patch was buggy (splatted a Symbol); fixed in make.py
  and rerun alone.
- Gate on the prototype: 12190 of 12190, 12m01.7s (gate_proto.log); baseline 12023.
- p06 (seed write, LinearizeDual, @ballocated/@belapsed): master and proto
  both 0 B, 1.92 ns, component and scalar (`p06_seed_alloc.jl`).
- p05 (3 fresh processes per tree, alternating; `p05_latency.out`): build
  1.02 vs 1.03 s; first by-hand gather of `w.f20[3]` 0.23 vs 0.18 s (proto
  slower, +2 gather_cell MIs; likely the first call of the cold `_location`
  code, not probed); second new address 0.0001 vs 0.001 s; new sub-value type
  0.026 vs 0.001 s (+1 MI); first series 0.094 vs 0.142 s.
- State: done; report next.

## M4: the ruled round's five checks

- R7 reworded (`src/diagnostics.jl` `_unseedable_clause`: "`T` fixes the type
  of `.c`, which stays as declared at the seeded scalar, so it takes no seed —
  a seed enters a `Float64` leaf a type parameter carries to the scalar
  (§14.10)", and the root-input clause in the same voice); rendering cases in
  `test/test_diagnostics.jl` updated.
- R14 test: `TupleStore` fixture and the reads at `test/test_readers.jl:235`.
  run4 (readers diagnostics build): 2245 of 2245.
- R5 cause (`p07_location_warm.jl`, `.out`): `_location`/`_leaves_before`
  specialize per cell type; their first call on the wide cell costs ~68 ms.
  Warming them on another type does not help (gather 0.235 s); warming on the
  wide cell itself drops the first gather to 0.169 s (master 0.179).
  Candidate fix is despecialization, not a workload line:
  `p07_nospecialize.patch` (not applied). In `mutant_tree` with it: first
  gather 0.178–0.208 s, new sub-value 0.008 s (was 0.027); precompile readers
  linearize 683 of 683.
- Examples then the gate launched in the background: `examples.log`,
  `gate_proto2.log`.
- Examples runner (`examples.log`): Longitudinal 344 of 344, exit 0.
- Final gate (`gate_proto2.log`): 12192 of 12192, 12m28.7s (+2 for R14; +169
  over the tip's 12023).
- Round done. Open: whether to apply `p07_nospecialize.patch`.

## M5: the despecialization applied (user's ruling)

- `p07_nospecialize.patch` applied to `src/readers.jl` (`_location` both
  methods and `_leaves_before` take `@nospecialize` type and chain).
- `_state_location(decl::Decls, layout::Layout, ci::Int, chain::Tuple)` still
  specializes on the chain's type only to pass it on; left as is, no test needs it.
- run5 (readers linearize precompile): 683 of 683. Gate: 12192 of 12192,
  12m29.7s (`gate_proto3.log`). Diff: 13 files, +521 / −160.
