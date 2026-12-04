# Prototyper's notes: the framework calls no constructor of a type it does not own

Worktree `no_constructors`, detached at `9681d307`. Probes in
`no_constructors_probes/`. Appended at each milestone.

## 0. Reading done (2026-12-04)

Read: AGENTS.md, code_rules.md, increment_rules (pipeline 1, prototype, long agents),
brief_rules (scope, tests and mutants), the record and amendment draft and its probes,
walk refusals' notes 8, 9, 11-15, code_map whole, spec sections and log entries named.

First observations from reading:
- §7.1's closed state vocabulary: `check_state_leaves` admits a `Float64` or an
  `SArray` of them in `x_init`, nothing else. So the stepper never advances a struct
  leaf by leaf. The record's "a value written leaf by leaf" can only be met at:
  linearization's `u` seed of a `[k]` index step on a static-array root input
  (`_seed_site!` calls `Base.setindex` then `scatter_cell!`), and `_drop_partials`.
- `_seed_site!` (linearize.jl:610) calls `Base.setindex(cell, seed, k)`, which for a
  `FieldVector` root input calls the author's constructor. A site Cut A does not reach.

## 1. Step 1, before any change (s01_read_effects.jl, .before.out)

At 9681d307, clean tree.
- The stepper advances no struct. A struct and a `FieldVector` in `x_init` are
  both `IllegalStateLeaf :wrapper` (§7.1's closed vocabulary). So "a value the
  stepper advanced leaf by leaf" is never a struct; nothing to observe there.
- A port written whole by its producer and gathered by a consumer: a normalizing
  struct (`NQ`, four fields over `sqrt`) re-normalizes at every gather. Over 200
  frames the consumer read differed from the producer's value in 61, by at most
  2 ulps. A validating struct port runs, since its producer built it valid.
- Linearization's `u` seed at `in[1]`, `in[2]` of a `FieldVector` root input:
  normalizing `NV` gives D = [0.4096 -0.48; -0.3072 0.36; 0 0] where an `SVector`
  gives the identity. The seed's own write, `Base.setindex` in `_seed_site!`,
  calls `NV`'s constructor at the `Dual` and projects (partials (0.64, -0.48, 0)
  for a unit seed on component 1); the second seed of the pass replaces
  component 2 and loses the first's projection there, and the read projects
  again. Validating `VV`: identity, no throw (the primal never moves).
- No validating throw is observable: every write path either builds the value
  through its constructor (a stage, `convert` at staging and conditions) or keeps
  the primal (the seed). The amendment's Rationale sentence on the stepper is
  not borne out as written; what is observed is the ulp drift at every gather and
  the projection at the seed.

## 2. Shape built (src), 2026-12-04

- leaves.jl: no StaticArray arm in nleaves, leaf_types, the four builders,
  _leaf_values. Struct arm emits `Expr(:new)` via `_rebuild_expr` (Tuple literal and
  NamedTuple `P(tuple)` stay). `_opaque` also holds for a concrete immutable
  `P <: Function` (reading: function type opaque). `mutable_position` replaced by
  `unstorable_position` (one walk): first type that is `_stored_mutable` or
  `_unstored_primitive` (primitive, not Real, not Enum). `_named_parts`/`_joined`
  give the SArray index spelling to leaf_names and to the position walk.
- build.jl: place! refuses `:mutable` or `:primitive` off `unstorable_position`;
  the two root-input checks read it; the lift's try/frame is gone; miss has no cause.
- declare.jl: chain = Number (zero, a throw framed as UserCodeFraming fn "zero"),
  Enum (first instance), SArray (`P(ntuple)`), Tuple, NamedTuple, fallback miss
  `:no_method`. `_construct`, `_refusing`, `_states_default`, `_call_default` gone.
  ProbeValueMiss(reason, inner, observed).
- diagnostics.jl: MissingProbeValue drops `cause`; reasons :no_method|:wrong_type;
  message names the method and the wrapper. IllegalPortType gains `:primitive`.
  `_probe_value_frame` keeps two branches (probe_value, zero).

## 3. Readings' probes

- s02_shape.out: new rebuilds Q4, WR(-1), RQ raw; SHermitianCompact walks as its
  6 stored leaves (old arm: 9) and round-trips ===; FieldVector named by fields;
  0 B gather/flatten, inferred. Malformed SArray{Tuple{3},Float64,1,4}: nleaves 4,
  leaf_names 3 (names keep the index arm), reconstruct builds a malformed value
  silently, chain's SArray method throws StaticArrays' size mismatch, framed as
  `probe_value` threw. Nothing can store a value of it (every SArray constructor
  refuses it), so no arm added.
- Non-isbits static arrays are one opaque leaf now (outermost rule):
  SVector{2,Matrix}, SVector{2,BigInt}, SVector{2,SizedPair}, SVector{2,Symbol}
  -> unstorable nothing. D-506's pin at "[1]" flips (port: legal handle; root:
  :handle_at_root). SizedVector over Vector stays :mutable at "" (_stored_mutable
  kept at the top of the walk and in retype).
- s03_closure: Cut A alone (walked) vs opaque. Owed probe: retype(ProbeDual,
  closure{Float64}) = closure{Dual}, concrete, isbits; new rebuilds it, f(10)=Dual 20.
  Walked: Float64 capture runs at both activations through Constant and an
  unpinned producer; capture-nothing is :no_leaves. Opaque: capture-nothing runs;
  Float64 capture via Constant runs, via an unpinned producer ConformanceFailure
  :field_type at ProbeDual (cell F{Dual}, value F{Float64}: a handle built from
  literals). String capture runs in both.
- Seam found, NOT built: linearize.jl `_seed_site!` calls `Base.setindex` on the
  cell, which calls a FieldVector's constructor at the Dual (s01: projection).
  Cut A does not reach it. Reading proposed: write leaf k through the walk
  (gather, replace leaf, reconstruct, scatter), refusing an index seed on a static
  array that is neither an SArray nor a FieldArray as :unseedable.

## 4. Tests written (2026-12-04), gate1 launched

- test_leaves: mutable_position -> unstorable_position; "[1]" pins inside SVector
  flip to nothing (opaque); new pins: primitive positions, function type one
  leaf, round trip of ZeroArgPair/NonNegative(-1)/Normalized/UnitFV through new,
  TypeError on a wrong leaf, SHermitianCompact 6 leaves, leaf_names of SArray of
  structs and FieldVector.
- test_build: probe value testsets rewritten into four (kinds valued; miss at any
  depth; author/zero framed; primitive refused). Retired: D-503, D-505, lift-frame,
  `:refused` pins. Fixtures gone: Clamped, HoldsPositive, Shifted, QuietOnly,
  TwoDefaults, KwDefault, Pegged, Flat3, Halved, RaisingDefault,
  HoldsPositiveBeside, PinnedProbed. RQuat gets §9.3's method. SVector{2,SizedPair}
  now builds.
- Flipped value -> miss: NoDefault, WithDefault (P() unused), Pair, Vec3 (no
  overflow), Banded (name default), PartialDefault (was framed), Positive
  (:refused -> :no_method), HoldsPositive/Shifted retired. Tuple{ZeroArgOnly,Float64}
  flips miss -> value. FloatOnly flips framed -> value at ProbeDual.
- test_diagnostics: roster and renderings follow; QuietValue fixture.
- test_linearize: BoundedPair gets a probe_value method.
- Step 6 sweep: no struct root input valued without a method in examples/,
  docs/src, README, companions. migration_outline.md:32 speaks of "constructor
  discipline that admits the walked scalar" for the walk rule, moot under Cut A.

## 5. Gate and state at the stop (2026-12-04)

- gate1.log (full gate, gate flags): 11622 pass, 2 errors, both test_build:
  FloatBound{Float64} root input (walk refusals' fixture) had no method; the kinds
  testset's oracle `retype_value` on Tuple{ZeroArgOnly,Float64} threw TypeError
  (`retype_value` converts every Float64 leaf, a pinned one too, and `new` does
  not convert). Fixed: FloatBound gets a method; the tuple pinned with literals.
- run2_build.log: `build` alone 548/548 under the gate flags. Every other file
  unchanged since gate1, so the gate total reads 11630/11630 by composition
  (baseline 11645 at 9681d307). Not re-run whole.
- Dual sweep: 157 covered, 63 skipped, 119 refused (baseline 158/63/118). One
  zero-argument fixture moved from covered to refused; not identified.
- Handed on: identify that fixture; run the gate whole once; examples runner
  (`julia --project=examples -e 'using Pkg; Pkg.test()'` after one
  `Pkg.instantiate()` in examples/test); mutants (`no_constructors_probes/mutants.py`,
  M1-M9, appends to mutants.out; do not run beside the gate); first-build
  measurement (`s07_measure.sh`, base/ is a git-archive copy of 9681d307 with the
  Manifest); s01 rerun after Cut A (expected: drift gone, seed still projects via
  Base.setindex); the `_seed_site!` reading (not built); docs wordings drafted in
  `no_constructors_probes/s08_docs_wordings.txt`.

## 6. Successor's checks (2026-12-04)

- Gate launched whole once, `gate2.log`, under code_rules' flags.
- `base/` gained `test/` (git archive of 9681d307's `test/`), so the
  before-runs of the probes load the suite's repl.jl there.
- Q1/Q2 probe `s09_names.jl`, `.out` (prototype) and `.before.out`:
  Tuple{ZA,Float64} is `:refused` (MethodError) before and a value after.
  leaf_names of a FieldVector: `[1]..` before, `x..` after; resolve_leaf
  takes `[k]` and refuses `.x` (:no_such_field) on both; descriptor kind
  "vector" on both; WalkingFaceAtFrozenEntry leaf `[1]`/`pose[1]` before,
  `x`/`pose.x` after; IllegalPortType :primitive positions `c.a` in a
  FieldVector, `c[1]` in an SVector (a Char port builds silently before).
- Q3 probe `s10_constructor_sites.jl`, `.out`, `.before.out`: counting
  constructors. Prototype: no store or lift call; remaining framework calls
  at dataplane.jl:478 (stage! of an SVector into a FieldVector face),
  conditions.jl:600 `_convert` (from :522 at init!/about, from
  linearize.jl:367 about the current point), linearize.jl:612 seed. A plain
  parametric struct root input is `ConditionResolution :unconvertible` at
  linearize on both trees (convert P{Float64} -> P{Dual} has no method).
- Allocation probe `s11_alloc.jl`, `.out`, `.before.out`: 0 B for every
  phase body in both arities and integrate!, at Float64 and LinearizeDual,
  on struct + FieldVector + SVector ports and a struct root input.
- Sweep probe `s12_sweep_diff.jl`, `.out`, `.before.out` (non-Diagnostic
  throws counted with refused, so 120/119): the one move is `FrameReader`
  (test_build.jl:471), covered -> `MissingProbeValue :no_method`; built
  alone, its root input `f` is `Pinned{Frame{Float64}}` and `Frame` has no
  `probe_value` method. `Unsynthesized` stays refused, :refused -> :no_method.
- s01 rerun on the prototype, `s01_read_effects.after.out`: the gather drift
  is gone (0 of 200 frames differ); the NV seed still projects (D row 1 =
  [0.4096 -0.48]); the struct-state and VV lines unchanged. The probe's
  "dirty: false" line is a probe bug (it asks git about test/src).
- Gate whole, `gate2.log`: 11630/11630 pass, exit 0, 12m00.8s; its sweep line
  reads 157 covered, 63 skipped, 119 refused. Examples launched, `examples1.log`.
- Examples, `examples1.log`: Longitudinal 344/344, exit 0.
- Mutants launched (`mutants.out`, `mutants.run.log`); diff hash before them
  in `diff_before_mutants.sha`.
- Mutants, `mutants.out`: M1-M9 all RED. Diff hash after them equals the hash
  before (3f4f5c35...), 9 files, 382+/557-.
- Q4 (coordinator): SizedVector over Vector with the static-array clause of
  `_stored_mutable` dropped; probe `s13_sized.jl`, `.baseline.out` (as is)
  and `.dropped.out` (with the change), then reverted.
- Q4 results: as is, every site `:mutable`. Dropped: retype(Marker|ProbeDual, SP)
  throws TypeError (TData<:AbstractVector{T}), _walked_type nothing, so every
  unpinned continuous port or entry is `:scalar_bound` (producer port and
  consumer face); a Pinned continuous entry fed by a continuous producer still
  fails on the producer's port; root input unpinned `:scalar_bound` at the face,
  Pinned `:handle_at_root`; discrete producer -> Pinned entry and discrete wire
  build and run, consumer reads the producer's own Vector (===), 0 B gather and
  bodies. A producer port declared `Pinned{SP}` builds and runs. VecBox (one
  Vector field) runs at every wire, handle_at_root at a root input.
  Red under the change (`q4_routed.log`): test_leaves.jl:226 (fail), :418 and
  :420 (errors, TypeError), test_build.jl:958 testset (error at :962, two
  diagnostics). Reverted; diff hash 3f4f5c35... as before.
- First build, `s07_measure.out` and `s07_measure.run2.out`: prototype 1.103 /
  1.095 s, base 1.074 / 1.085 s (means of three); six-run means 1.099 vs
  1.080 s, +19 ms (+1.8%). No other julia live; load average about 4 on 10
  cores (other sessions' non-julia work).
- Final state: diff hash 3f4f5c35..., 9 files, 382+/557-; nothing in src/ or
  test/ changed by the successor.

## 7. The revision after the readings round (2026-12-04)

Rulings: real tree's notes_no_constructors.md section 12; the coordinator's
A-D. Built so far:
- A. `_stored_mutable` removed; `_unstorable_position`, `retype` and
  `place!` call `ismutabletype`. Pins: test_leaves (SizedVector over Vector
  no position, one leaf; retype throws, _walked_type nothing); test_build's
  SizedPair testset rewritten (:scalar_bound both ends, Pinned both ends
  builds, pinned root input :handle_at_root); `emitted(SVector{2,SizedPair})`
  dropped.
- B. resolve_leaf: index step needs SArray; `.name` refused on SArray only.
  descriptor `_kind_marker` SArray; `_vector_tap_remedy` SArray. Pins:
  Pose3 marker -> struct x,y,z; test_readers FieldVector `.z` reads, `[3]`
  :not_indexable, SVector `.data` :no_such_field; test_linearize BoundedPair
  `in.v` :unseedable step ".v", `in[1]` ReadResolution :not_indexable.
  Reading: the `nothing` branch of `_walked_type` in the u tap is now
  unreachable (a seedable chain lands on a Float64 or SArray-of-Float64 root).
- C. SEAM at conditions.jl:522: trim's seeded plan resolves Dual-carrying
  authored root-input values (`in = d.u`) at T; the literal rule converts
  them to the declared type at Float64, which drops or refuses them. Built
  only linearize.jl's operating-point lift by `_embed` (always the declared
  type there); conditions.jl:522 left as is. CHECKPOINT_ORIGIN and its
  message branch removed (no producer left).
- D. PartialDefault, Banded, Vec3 retired; comments fixed; Frame gets a
  probe_value method.
- Routed run `rev_routed1.log` launched. Mutants script `mutants2.py`
  (M1-M15).
- Routed `rev_routed1.log`: 4573/4573; sweep 158/63/118.
- Seam probe `seam_literal.log`: the literal rule at conditions.jl:522
  (convert to the Float64 declared type, then `_embed`) fails the package's
  own precompile workload: trim's seeded `compile_plan` refuses
  `disturbance = Dual(0.3, 1.0)` as ConditionResolution :unconvertible.
  Reverted; diff hash f5957816... before and after.
- Gate whole `gate3.log`: 11621/11621, 12m05s, sweep 158/63/118. Diff 15
  files, 482+/649-, hash f5957816... Examples `examples2.log` launched; then
  `mutants2.py` (M1-M15) -> `mutants2.out`.
- Examples `examples2.log`: 344/344. Mutants `mutants2.out`: M1-M15 all RED;
  diff hash f5957816... before and after. Report delivered; handed on: the
  seam at conditions.jl:522 (readings in the report), the about-form pin left
  at :unconvertible, the docs wordings.

## 8. The rebase (2026-12-04)

Rebase onto master's tip `ed4bb5ed` (the walk refusals' fix `85d99e5c`).
- Step 1: `git diff` saved as `no_constructors_probes/rb_prototype_at_9681d307.patch`,
  SHA-1 f59578164959f00f4152a9c8770dac5e4d7a5a73, equal to `diff_before_mutants2.sha`.
- Step 2: `git checkout -f --detach ed4bb5ed`, `git apply --3way` of the saved
  patch, `git reset -q`. Twelve files clean; three with conflicts.
- Step 3, conflicts:
  - src/leaves.jl, `retype` docstring: the patch's drop of the static-array
    clause (section 12) over the fix's reflow.
  - test/test_build.jl, fixtures: both kept (the patch's `probe_value` for
    `FloatBound`, the fix's `FloatBoundPair`).
  - test/test_build.jl, the SizedPair testset: the patch's replacement
    (section 12, the clause goes); the fix's D-506 citation (F6) carried into
    its title.
  - test/test_build.jl, the fix's new co-consumer testset kept whole, before
    the patch's renamed "each kind the framework values" testset.
  - test/test_linearize.jl, two hunks: the patch's BoundedPair comment and its
    CountedPair/Drifting block, with the fix's TimedDecay comment moved above
    `struct TimedDecay` (F5).
- Step 3, overlaps: the fix's `FloatBoundPair{Float64}` root input builds in its
  testset (three cures, four pinning reads), so under the strict chain (N1, N4)
  it takes `probe_value(::Type{FloatBoundPair{Float64}}) = FloatBoundPair(0.0, 0.0)`,
  as the patch gave `FloatBound`. No other: the patch touches none of
  `_check_wires`, `pinning_consumers`, `_accepts_wire`, `_walked_type`'s body or
  `WalkingFaceAtFrozenEntry`; the fix reads none of `_stored_mutable`,
  `mutable_position`, `MissingProbeValue`, the retired fixtures or `Frame`.
  Sweep for retired names in src/test/ext/examples: none.
- Step 3, a second overlap the merge hid: the patch had retired `PinnedProbed`
  (the lift frame's second remedy) and the fix's new testset uses it. Restored
  at master's place with a new comment ("Any type `P` as a `Pinned` entry ...").
  The first routed run, started before this, was stopped (`rb_routed_aborted.log`).
- New seam: the fix's stand-in branch of `pinning_consumers` (`candidate =
  _walked_type(T, entry)` where no type walks from the root input) now reads
  this patch's walk of a `SizedVector` over a `Vector`, which no longer walks.
  Probe `rb_seam_probe.jl`/`.out`: `fed(Probed{Pinned{SizedPair}}(), :q)` and
  `fed(DProbed{SizedPair}(), :q)` are `:handle_at_root`, root walked type
  `nothing`, and the carried structure names `c` pinning, CONTINUOUS and
  DISCRETE. Pinned in the SizedPair testset (the one pin became a loop of two,
  +3 assertions). Mutant M16 added to `rb_mutants.py`: the static-array clause
  restored at `pinning_consumers`' root walk alone.
- Routed run relaunched: `rb_routed.log`.
- Routed `rb_routed.log`: 4613/4613, exit 0, sweep 158/63/118. Against
  `rev_routed1.log` (4573): build +39, diagnostics +1, the rest equal.
- Gate launched: `rb_gate.log`; diff SHA-1 at launch in `rb_diff_at_gate.sha`.
- Gate `rb_gate.log`: 11661/11661, exit 0, 11m26s, sweep 158/63/118. Per file
  against master's 11682: leaves +34, build -41 (-44 prototype, +3 seam pin),
  readers +3, linearize +1, diagnostics -18. 11682 - 24 + 3 = 11661.
- Examples launched: `rb_examples.log`.
- Examples `rb_examples.log`: 344/344, exit 0.
- Diff SHA-1 before mutants: bcf4eb83f38d25e3c40d303d66000aa6ffbcc3c2
  (`rb_diff_before_mutants.sha`). `rb_mutants.py` (M1-M16) launched -> `rb_mutants.out`.
- Mutants `rb_mutants.out`: M1-M16 all RED; M16 red in the SizedPair testset
  alone. Diff SHA-1 after: bcf4eb83... (`rb_diff_after_mutants.sha`), equal.
- Patch `../no_constructors.patch`, SHA-1 bcf4eb83f38d25e3c40d303d66000aa6ffbcc3c2,
  15 files, 490 insertions, 642 deletions. `git apply --check -R` in the
  worktree passes; forward `--cached --check` on a throwaway index read from
  `ed4bb5ed` passes.
- Docs: no sentence 9a0a4290 wrote into spec.md or log.md is made false or
  stale (the fix's testset that pins them is green on the rebase). Left for the
  code commit: `src/linearize.jl:197-198`'s `# Design:` header still cites
  D-428, whose whole position the patch retires; it takes the new entry's
  number. The D-263 annotation at log.md:11760 is stale (not in report 3).
- Worktree: detached at ed4bb5ed, the diff unstaged, no commit, no stash.
- Citation sweep after D-507 landed (`5b09bd80`): 44 citation edits over the
  patch's added comments, docstrings, headers and testset titles (D-501 -> D-507
  where D-507 rules, both where a line states both; D-507 added where a line
  states a D-507 ruling), `src/linearize.jl:198` D-428 -> D-507, four blocks
  reflowed. Message strings left as built. No D-428/D-503/D-505 left in
  src/test/ext. `test/imports.jl`: `unstorable_position` at its alphabetical place.
- Routed `rb_routed2.log`: 4613/4613, exit 0, sweep 158/63/118.
- Patch regenerated: SHA-1 ad63240619dc11dc728968545618675cf597aecd, 15 files,
  503 insertions, 651 deletions; `git apply --check -R` passes. Worktree still
  detached at ed4bb5ed, diff unstaged.
