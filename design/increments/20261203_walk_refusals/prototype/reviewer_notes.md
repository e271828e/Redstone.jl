# Reviewer notes: the walk refusals, code commit `9681d307`

## Milestone 1 (reading done, first probes)

Expectations written before running: storage check reads one level of fields only
(nested immutable wrappers over a Vector escape); abstract co-consumers of a root
input with no walked type are not covered by the spec sentence "each concrete entry
left pins it"; message heuristic reads payload.

- p01_sweep: state site refuses bounded FieldVector and FB as IllegalStateLeaf :wrapper (sound).
  Failed :scalar_bound build carries structure = nothing.
- p02_root_abstract: FINDING. Root input of BP{Float64} (FieldVector, T<:AbstractFloat)
  with a pinning consumer (Pinned or discrete) and an abstract continuous co-consumer
  (AbstractVector{Float64}, StaticVector{2,Float64}, AF{Float64}) builds at nominal and
  throws raw InternalInvariant from _probe_input at (Float64, ProbeDual). The wire
  analogue is refused as WalkingFaceAtFrozenEntry at nominal too.
- test_linearize.jl: new fixtures inserted between TimedDecay's comment and its struct.

## Milestone 2 (storage check probes p03, p04)

- SizedMatrix over Matrix, SizedVector over MVector, mutable FieldVector: :mutable at "" (wire, root,
  Pinned root, nominal and both) and at "[1]" inside an SVector. Sound. In a struct field, a non-isbits
  Tuple or NamedTuple they are opaque handles (wire builds, root :handle_at_root), by D-237.
- FINDING (storage escapes one level): _stored_mutable reads direct fields only.
  SizedVector over a SubArray of a Vector: mutable_position nothing; wire builds at nominal; Pinned wire
  builds at both; discrete wire builds at both. At run the consumer declared SVSUB receives a
  SizedVector{2,Float64,Vector{Float64}} (another type) and each frame allocates 80 B more than a Float64
  control (p04). SizedVector over SizedVector over Vector: refused as :scalar_bound (cure "Pinned"),
  Pinned then ConformanceFailure; the storage is the real cause.

## Milestone 3 (bound p05, messages p06, cures p07, parent p02)

- p05: :scalar_bound at port, face, NoFeedthrough face (declared as written), root consumer face, two levels
  down (SVector, NamedTuple, Tuple), bound on a non-scalar parameter, a bounded custom Real; Pinned
  and NoFeedthrough{Pinned} build; discrete consumers build; nominal and both alike. Sound.
  State with a bounded custom Real is IllegalStateLeaf :eltype.
- p06: all message sentences render; new WFAFE arm also raised for a discrete producer ("Pinned too"
  reads slightly off there: the producer is pinned by tier). Message arm cites (§6.1, §8.2), not D-506.
- p07: both cures of each message build.
- Parent worktree created at ../walk_refusals_review_parent (251bc963).
- p02 on parent: the root/abstract co-consumer case threw raw TypeError at both; on 9681d307 it throws
  raw InternalInvariant at both and builds at nominal, while the wire analogue is refused at nominal.

## Milestone 4 (sweep and docs read; gate running in background)

Sweep: assembly.jl:812 (_walked_type, P isa Type), build.jl:42 retype_value (state is Float64 or SArray
of Float64 by check_state_leaves, before), declare.jl:837 contract_at (Float64 readers identity; Marker
reader = wire pass after the walk refused; Dual reader = pinning_consumers on a structure past the walk,
R4), build.jl:533/551/561, build.jl:903/911/943 _accepts_wire, build.jl:1662 _probe_input (no throw from
retype, but returns false -> InternalInvariant, finding 1), linearize.jl:546 read cursor (state types only),
linearize.jl:565/570, diagnostics.jl:480 (observed is V_M, a Type, at its one raiser), leaves.jl:421.
_accepts constructs no type. ext/: no call.
Docs: spec 3280 "The build has refused every entry that would walk it ... each concrete entry left pins it"
and D-506 Position bullet 3 omit abstract co-consumers (finding 1's docs side). D-506 "Pinned cures every
case" false for SVSV (Pinned -> ConformanceFailure). Code map _accepts_wire line says the abstract arm
"refuses a producer with no walked type" (it still admits V <: P). retype docstring line not reflowed.
D-263 annotation "refused unless Pinned" omits the discrete tier. Testset names cite D-237/D-263, not D-506
as the record's section 13 says.

## Milestone 5

- Gate on 9681d307, Julia 1.13.3, sandbox flags: 11645 of 11645 (probes/gate.log, 11m25s).
- p05 on parent: unbounded-entry Float64-only builds threw raw TypeError at the tip too; no regression.
- Mutants running: probes/mutants.py (builders' 16 + R17,R19,R21,R22,R23,R24,R26,R32,R33,R34).

## Milestone 6 (mutants)

probes/mutants.out, mutants_wide.out. Builders' M1-M16 all red on 9681d307. Own: R17 red (drop the
nothing guard in _root_input_cell), R24 red (drop the observed check in the message), R33 red (drop
V <: P in _accepts_wire), R34 red (root cell Any). Survivors: R19 (abstract co-consumer counted as
pinning; survives test_build whole, show, descriptor, linearize) = missing test tied to finding 1;
R22 (declared = P instead of written; survives test_build whole and diagnostics) = missing test with a
NoFeedthrough entry; R21 (catch every error), R23 (drop leaf === nothing), R26 (ProbeDual as witness),
R32 (all for any) = acceptable, equivalent under every known raiser/type.
Examples running in background.

## Milestone 7 (examples, first build) and close

- Examples on 9681d307: 344 of 344 (probes/examples.log).
- First build, Longitudinal at (Float64, ProbeDual), fresh process, --startup-file=no, interleaved
  (probes/firstbuild.out): commit 1.104/1.114/1.201 s (mean 1.140, median 1.114); parent
  1.099/1.165/1.141 s (mean 1.135, median 1.141). Difference within the run-to-run spread.
- Both worktrees clean. Parent worktree ../walk_refusals_review_parent left in place.
- Report handed back.

## Delta review at 466c2f4a (fix 85d99e5c, docs da0b68cb, 9a0a4290)

- Worktree moved to 466c2f4a. p08_delta: F1's shapes all refused at nominal and both, root branch message
  correct at each raiser (Pinned, discrete, NoFeedthrough on either side, AF, StaticVector).
- FINDING: a root input of a non-parametric FieldVector{2,Float64} (Pt) with an unpinned abstract
  co-consumer (AbstractVector{Float64} / StaticVector{2,Float64}) is now refused at nominal (it built at
  nominal before, InternalInvariant at Dual) with the old arm's text: "frozen ... `in` declares Pt there,
  which walks with the activation — remove the entry's Pinned". Every clause false; "`in`" not "root
  input". The wire analogue had the same wrong text before (pre-existing). D-506's "No instance of that
  case is known" is false.
- FINDING: pinning_consumers parts from the walking twin beyond the recorded limit on Union{R,Nothing}
  entries, continuous, Pinned and discrete alike (not named at the no-walk root, named at the twin).
  Pinned{Any}/DC{Any} not named in either case, so spec's "pins it when it refuses to walk, by Pinned or by
  its tier" over-claims for entries retype leaves unchanged.
- Linearize u tap with a discrete consumer: my probe model failed DeploymentInvalid :unanchored; not reached.
- Gate running (gate2.log); mutants4.py ready (R22, N1-N6, N8).
- Gate at 466c2f4a: 11682 of 11682 (gate2.log). p08 on parent: the Pt root model built at nominal and threw
  InternalInvariant at Dual there; walking-twin names identical to the parent's.
- mutants4.out: R22 red; N1, N3, N4, N5, N6, N8 red; N2 (entry read at T instead of Float64 before its
  own walk) survives, equivalent. R19's line is gone; its successor is the fixer's P1 (red).
- Docs: spec 3289-3291, D-506 bullet 3 and code map say an entry pins "when it refuses to walk, by Pinned
  or by its tier": false for Pinned/discrete entries retype leaves unchanged (Any, Union{R,Nothing}).
  D-506 Rationale "the two tests part on one entry" false (Union{R,Nothing}); "No instance of that case is
  known" false (Pt).
- Examples at 466c2f4a: 344 of 344 (examples2.log). Worktree clean at 466c2f4a. Parent worktree no longer needed. Delta report handed back.

## Last delta at 8f16d269 (docs 2409fe50, fix 8f16d269)

- p09_last: _entry_walks judges Union, UnionAll, Vararg (with and without T), NoFeedthrough (stripped
  before), nested SVector{2,T}, Type{T} correctly. Renderings 1-4 and 11 read right. Q{T} <: AbstractVector{Float64}
  (walks, supertype fixed): message says "a type that does not follow the scalar", false; the mixed-case
  limit sentence was dropped from D-506. Union entry fed a walking producer keeps the old arm's
  "remove the entry's Pinned" (pre-existing).
- Gate 11675 of 11675 (gate3.log). mutants5: E2, E3 red; E1 (Vararg arm), E4 (recursion) survive,
  missing tests; E5 (drop leaf===nothing) equivalent.
- pinning_consumers comment line not reflowed (build.jl:540).
- Examples 344 of 344 (examples3.log). Worktree clean at 8f16d269. Reported.
