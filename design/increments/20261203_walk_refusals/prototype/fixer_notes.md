# Fixer notes: the walk refusals review, worktree `walk_refusals_fix` at `6964adde`

## Leg 1, milestone 1: the adjudicated edits made (2026-12-04)

- F4: test_build.jl, `:scalar_bound` testset, `fed(Probed{NoFeedthrough{FloatBound{Float64}}}(), :q)` asserts `declared === NoFeedthrough{FloatBound{Float64}}`.
- F5: test_linearize.jl, `BoundedPair`/`Decaying` block moved above TimedDecay's comment.
- F6: code_map.md leaves.jl clause reworded ("decides ... on its declaration alone"); `retype` docstring reflowed; testsets cite (§4.3, D-237, D-263, D-506) [§4.3 in place of §4.4] and (§8.2, D-263, D-506).
- Message arm: "too" dropped, "(§6.1, §8.2, D-506)"; rendering assertion updated to the full tail.
- Next: routed subset in background, log in walk_refusals_fix_probes/subset1.log.

## Leg 1, milestone 2: F2 probe (f2_storage.jl/.out)

- Each predicate swapped into `Redstone` in the probe process only. A (the user's formulation) refuses as :mutable at "" exactly: MFV, MVector, SizedVector over Vector / MVector / SubArray / SizedVector-over-Vector, SizedMatrix over Matrix, SizedVector with abstract storage. Admits SVector, SMatrix, isbits FieldVector, SizedVector over SVector, SVector{Symbol}, SVector{H}, SVector{Real}.
- A also refuses FVA (FieldVector with untyped fields): builds today, allocates 32 B/frame more than FV (boxes).
- A misses non-isbits-element arrays over a wrapper: SizedVector{2,Symbol,SubArray{Symbol..}} builds and arrives as SizedVector{2,Symbol,Vector{Symbol}} (+~200 B/frame); SizedVector{H} over SizedVector{H} over Vector is ConformanceFailure today and under A.
- SizedVector over SVector: ConformanceFailure :field_type at every site today and under A/B (isbits, untouched by every predicate).
- B as first written wrongly refuses SVector{2,Real} (Tuple{Real,Real} not concrete); B' (f2b) fixes that.

## Leg 1, milestone 3: subset and mutants

- Routed subset under the sandbox flags: 4598 of 4598 (subset1.log), against 4597 at the prototype; +1 is F4's assertion. Dual sweep 158/63/118 unchanged.
- mutants.py/mutants.out: R22 (declared = P) RED in build (579/580); T1 ("too" restored) RED and T2 (D-506 dropped) RED in diagnostics, both at test_diagnostics.jl:1524. Tree text restored from memory after each.
- F2 second pass (f2b_predicate.out): B' (tuple of an abstract eltype admitted) agrees with A on every asked type and adds the two non-isbits-element wrapper types. `SizedVector{2,Float64,SVector{2,Float64}}(SVector(...))` constructs a SizedVector over a Vector, so that row's type has no value by its constructor.
- Next: F1 baseline probe (f1_root.today.out), then the throwaway check (f1_throwaway.py), subset + examples, git checkout src/build.jl.

## Leg 1, milestone 4: F1 probe

- Today (f1_root.today.out): the four F1 shapes build at nominal and throw InternalInvariant at both. At nominal `show` prints the routes with `c/q pinned by declaration` (or by tier) and `d/q` unmarked; the descriptor's root input says pinned, pinned_by [c/q]; pinning_consumers names c alone. A discrete abstract co-consumer, `Pinned{AbstractVector{Float64}}` and `AbstractVector{<:Real}` build at both.
- Throwaway (f1_throwaway.py, f1_throwaway.patch, with a stderr line per firing): routed subset 4598/4598 with zero firings (f1_subset.log); examples 344/344 with zero firings (f1_examples.log). Newly refused existing models: 0.
- Under the check (f1_root.check.out) the F1 shapes are refused at nominal and at both; the payload is ("d", :q, producer_path "", producer_port :in, leaf nothing, declared = entry at marker, observed = root type BP{Float64}); a refused build carries no structure. The three cures and the control still build.
- The message renders "`in` declares BP{Float64} there": false at a root input, which declares nothing. Wording proposed in the reply, not built.
- src/build.jl restored by git checkout.

## Leg 1, milestone 5: F3's arm (f3_pinning.out)

- A `Pinned{AbstractVector{Float64}}` or discrete `AbstractVector{Float64}` co-consumer is listed as pinning at a root that walks (SVector) and not at one with no walked type (BP): the `isconcretetype` arm. Raised in the reply as open.
- Leg 1 reply sent; final patch not written. Tree holds the six-file leg-1 diff, uncommitted.

## Leg 2 (rulings received; worktree moved to da0b68cb with leg1.patch reapplied)

- Item 1 built in `_check_wires`' root-input loop as an `elseif` after the bound clause on abstract co-consumers; the grouping carries each consumer's entry at the marker (`marker_types`). No tier test and no `Pinned` test: a `Pinned` or discrete entry reads at the marker as declared (contract_at: `_unmarked` for discrete, `retype_entry` -> P for Pinned), which equals its `Float64` entry, so the bound clause just passed implies the marker check passes. The tier and Pinned mutants are equivalent mutants by construction.
- Item 2 built: a branch on `isempty(d.producer_path)` inside the new arm, the coordinator's wording.
- Item 3 STOPPED: f3b_one_test.jl/.out. Walking test read on unbounded twins vs candidates at the bounded root: present arm misses Pinned/discrete AbstractVector{Float64}; R (entry refuses its own walk) misses bounded-scalar abstract entries (AbstractVector{<:AbstractFloat}, Pinned or not); S (nearest walkable supertype) wrongly lists entries naming the root's constructor (`BP`, `Pinned{BP}`, `FloatBound` UnionAll, discrete). R cannot replace the walking test at a walking root (D-168: the cell pins under AbstractVector{<:AbstractFloat}, and the descriptor's `pinned` would read false). Spec §8.2's two sentences disagree on AbstractVector{<:AbstractFloat}.
- Item 4 waits on item 3. Item 5 tests written (test_build new testset with `FloatBoundPair` and `cofed`; test_diagnostics root rendering). Code map: build.jl and diagnostics.jl sentences for items 1-2.
- Running: subset2.log, then mutants2.py -> mutants2.out. Gate and patch held until item 3 is ruled.

## Leg 2, milestone: items 1, 2, 5 tested; stopped at item 3

- Routed subset: 4626 of 4626 (subset2.log), build 607; Dual sweep 158/63/118.
- Mutants (mutants2.out, mutants2b.out): R22 red (606/607), T1 red (two failures), T2 red, C1 (root check removed) red (1 errored), C2 (root branch removed, mutants2b) red. Tier and Pinned mutants not run: no such tests exist (equivalent by construction).
- Interim diff: walk_refusals_fix_interim.patch (seven files). Gate, examples and final patch held for item 3's ruling; item 4 waits on it.

## Leg 3 (item 3 ruled: R; worktree moved to 9a0a4290 with leg2.patch reapplied)

- `pinning_consumers`: candidate = the walked root type, or where none exists the entry's own walk (`_walked_type(T, declared_at(u_types, inst, tier)[face])`, the Float64 entry); pins = candidate === nothing || !_accepts_wire(input_type, candidate, T). Header comment and Design line (D-506) updated.
- Code map sentence: "A root input no type walks from keeps its declared type in `_root_input_cell`, and an entry pins it when the entry refuses to walk itself, by `Pinned` or by its tier (D-506)."
- Item 4 test in the leg-2 testset (renamed, §13.9 added): Pinned and discrete AbstractVector{Float64} named, AbstractVector{<:Real} and AbstractVector{<:AbstractFloat} (limit, D-506 comment) not; direct and descriptor `pinned_by`.
- mutants3.py: R22, T1, T2, C1, C2, P1 (R19 successor), P2 (concrete-only arm). Running subset3.log, then mutants, gate, examples.

## Leg 3, close

- Routed subset 4634/4634 (subset3.log), build 615; gate 11682/11682 in 11m56s (gate.log); examples 344/344 (examples.log). Dual sweep 158/63/118 on both.
- mutants3.out: R22, T1, T2, C1, C2, P1, P2 all RED.
- Patch: walk_refusals_fix.patch, 357 lines, seven files; checked to apply to a 9a0a4290 export and in reverse on the worktree. Worktree left at 9a0a4290 plus the patch, uncommitted.

## Leg 4 (delta check D1-D3; worktree at 2409fe50, clean, then edited)

- D1: `message(::WalkingFaceAtFrozenEntry)` chooses the new direction by `_entry_walks(d.declared)` (the marker scalar among the declared entry's parameters, Vararg entered), not by the producer's walked type. Wording: "... but `a/o` declares X there," / "... but root input `in` takes X from its concrete consumers," then " a type that does not follow the scalar — mark the entry `Pinned`, or declare it so that this type satisfies it at every activation (§6.1, §8.2, D-506)". Kind docstring reworded. d1_messages.jl/.out: four raisers render so; both cures build at both activations at each.
- D2 wording: build.jl header and site comment ("refuses its own declaration retyped to `T`", the Union named in the limit); code map pinning sentence, diagnostics sentence, and the leaves.jl sentence no longer lists the message as a reader of `_walked_type`; test_build testset name and comments.
- D3: test_build adds the Pose3 root shape to the refused loop, the PoseOut wire with payload, Pose3-root cures; test_diagnostics renders both branches for Diagonal and Pose3.
- Running subset4, mutants4 (D1 + my seven + reviewer's N1 N3 N4 N5 N6 N8), gate4, examples4.
- Leg 4 close: subset 4651/4651 (build 630, diagnostics 1173); gate 11699/11699 in 11m41s; examples 344/344; Dual sweep 158/63/118. mutants4.out: all 14 RED (D1 red at test_diagnostics.jl:1527 and :1536). Patch walk_refusals_fix2.patch, five files, applies to a 2409fe50 export.

## Leg 5: rebase onto 6d9f7c47

- `git apply -3` of walk_refusals_fix2.patch applied cleanly (staged; unstaged with `git reset -q`, index only).
- Under the strict chain a Pose3 root input is MissingProbeValue (test_build pins that Pose3 has no probe_value), so the Pose3 root was dropped from the cures loop; it stays in the refused shapes, refused before any probe value.
- d1_messages_rebased.jl/.out (probe_value for Pose3 and BP defined in the probe process): the four renderings are identical to leg 4, and both cures build at both activations at each raiser.
- Code map: my three sentences fit 6d9f7c47's entries; every reader named still calls `_walked_type`. 6d9f7c47's own "A static array's walk as any struct's do (D-507)" reads oddly; not mine, left.
- Running subset5, mutants5 (D1), gate5, examples5.
- Leg 5 close: subset 4627/4627, gate 11675/11675 (11m25s), examples 344/344, Dual sweep 158/63/118; D1 mutant RED at test_diagnostics.jl:1494 and :1503. Patch walk_refusals_fix2_rebased.patch applies to a 6d9f7c47 export.

## Leg 6 (8f16d269): _entry_walks asserted directly (imports.jl gains it), pinning_consumers comment reflowed; diagnostics+build 1743/1743; E1 and E4 RED at test_diagnostics.jl:1511; walk_refusals_fix3.patch 54 lines, 3 files, applies to 8f16d269.
