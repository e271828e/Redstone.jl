Delta review at 466c2f4a: fix 85d99e5c, docs da0b68cb and 9a0a4290. F1 is fixed, and so are F3 to F6. The gate passes 11682 of 11682 and the examples 344 of 344. The new code has no test failures and no silent gaps. The delta's findings are one wrong message on a newly reached raiser, and three statements in the docs that are false. My worktree is clean, detached at 466c2f4a.

## Findings on the delta, most severe first

**D1. Defect, with a docs error: the new root-input check fires at a root input that does follow the scalar, and gives that case the wrong message.**
- **Shape:** a non-parametric `struct Pt <: FieldVector{2,Float64}` as the root input. `PC{Pt}` consumes it, and an unpinned continuous co-consumer declares `AbstractVector{Float64}` or `StaticVector{2,Float64}`.
- **Before:** on 251bc963, which behaves like 9681d307 here, the model built at nominal and threw a raw `InternalInvariant` at the Dual (probes/p08_delta.parent.out).
- **Now:** it is refused at nominal. The refusal itself is right: at the Dual, `Pt` cannot satisfy `AbstractVector{Dual}`, and the wire of the same shape was already refused at nominal.
- **The message is wrong:** "`d/q` is declared AbstractVector{T}, frozen, but `in` declares Pt there, which walks with the activation — remove the entry's `Pinned` …".
  - Every clause is false. The entry is not frozen or `Pinned`, and `Pt` does not walk.
  - It also says "`in`" where it should say "root input `in`".
- **The wire's message:** the same old-arm text has been wrong for the `Pt` wire since before this increment.
- **Docs:** D-506's Rationale says "No instance of that case is known". A FieldVector with fixed `Float64` fields is a common instance. It is not D-236's mixed case: `Pt` has no parameters at all.
- **Fix I'd suggest:** choose the message arm by whether the entry walks (its marker form differs from its Float64 form), not by whether the producer has a walked type. That would put both the `Pt` wire and the `Pt` root into the new direction's text.
- **Newly refused nominal-only models:** these `Pt`-shaped root models are now refused at nominal where they used to build. That matches the wire, but it is a question for the user if nominal-only users matter.
- **Probes:** p08_delta.jl, section B, in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_probes/`.

**D2. Docs error, and a question for the user: R names wrongly beyond the recorded limit.**
- **Method:** I compared a no-walk root `BP{T<:AbstractFloat}` with its walking twin `BPW{T<:Real}`, with `c = Pinned{root}` and 18 co-consumers (p08, section C).
- **Union entries:** `Union{R,Nothing}` parts the two in all three forms: unpinned continuous, `Pinned`, and discrete. It is not named at the no-walk root and is named at the twin.
  - **Cause:** `retype` leaves a `Union` unchanged, so R's "own walk" reads it as admitting itself.
  - **Docs:** D-506's Rationale says "the two tests part on one entry", which is false.
  - The root input stays pinned either way. Only the names in `show`, the descriptor and linearization differ.
- **Entries the walk leaves unchanged:** `Pinned{Any}` and `DC{Any}` are not named in either case. The code agrees with the walking case there.
  - **Docs:** the spec (§8.2, lines 3289-3291), D-506's third bullet and the code map all say an entry pins "when the entry itself refuses to walk with the scalar, by `Pinned` or by its tier". A discrete or `Pinned` entry that `retype` leaves unchanged (`Any`, a `Union`, a `UnionAll`) is never named.
  - What the code really tests: the entry pins when it does not admit its own walked form.
- **Suggestion:** reword those three places to the test the code applies, and either add `Union` entries to the recorded limit or ask the user.

**D3. Missing test, small.** No test pins the check firing at a root input that walks (the D1 shape). Pinning it would go with D1's message fix.

## Each fix against its finding

- **F1:**
  - Refused at all six p02 shapes and the variants, at nominal and at both activations: a Pinned, discrete or `NoFeedthrough{Pinned}` consumer, with an `AbstractVector`, `StaticVector`, `AF` or `NoFeedthrough{AbstractVector}` co-consumer.
  - The payload is right: path `d`, producer path "", leaf `nothing`, the entry declared at the marker.
  - The root branch of the message renders correctly at each raiser (p08, section A).
  - Every cure builds, as do `Pinned`, a discrete co-consumer and `AbstractVector{<:Real}`.
  - No model in the suite or the examples is newly refused.
- **R in `pinning_consumers`:**
  - When the root input walks, the names are identical to the parent's for all 18 entries (diff of p08_delta.out against p08_delta.parent.out).
  - When it does not, every entry outside D2 matches the twin: `Any` in each form, `Pinned`, discrete and `NoFeedthrough{Pinned}` abstract entries, `AbstractVector{<:Real}` with and without `NoFeedthrough`, the `UnionAll` `BP`, a second concrete discrete or `Pinned` consumer, and `Pinned{StaticVector}`.
  - An unpinned `StaticVector`/`FieldVector` co-consumer is refused by F1, as it should be.
- **F3 and F4:** the fixer's P1, which succeeds R19 because its line is gone, is red, and R22 is red.
- **F5:** the comment now sits above `TimedDecay`.
- **F6:** the code map's `_accepts_wire` sentence, the reflowed docstring, the D-263 annotation's continuous tier, the testset citations, the dropped "too", and the D-506 cite are all correct.
- **Other docs sentences that match the code:**
  - The rest of the §8.2 paragraph: the refusal of unpinned continuous entries, the concrete entries refused for their own type, the abstract entry refused as on a wire, and the `AbstractVector{<:AbstractFloat}` limit.
  - D-506's Rationale paragraph on checking the co-consumers at the structure step, and its paragraph on testing neither tier nor `Pinned`. The code bears out that the check can fire only on an unpinned continuous entry.
  - Appendix C's entry.
  - The code map's wire-pass and diagnostics sentences.

## Mutants

- **The fixer's seven** (fix/mutants3.out): all red.
- **Mine** (probes/mutants4.py and mutants4.out, M0 green):
  - R22: red.
  - N1, the candidate as the entry read at T: red.
  - N3, the walk clause reading the Float64 entry: red.
  - N4, the walk clause at Float64 in place of the marker: red.
  - N5, the payload `declared` at Float64: red.
  - N6, `leaf = ""`: red.
  - N8, marker types filled from `ins_F`: red.
  - N2 survives: it reads the entry at T rather than at Float64 before its own walk. This is acceptable as equivalent. A `Pinned` or discrete entry reads the same at both, and the only other entries that reach the arm are unpinned abstract ones, whose retype is idempotent. It survives test_build whole, show, descriptor and linearize.

## Totals

- **Gate:** 11682 of 11682 at 466c2f4a, Julia 1.13.3, sandbox flags, 11m26s (probes/gate2.log).
- **Examples:** 344 of 344 (probes/examples2.log).

## Not reached

The linearize `u` tap with a discrete consumer of a root input that has no walked form. My probe model was refused as `DeploymentInvalid :unanchored` before it got there.

## Parent worktree

`/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_parent` (251bc963) is no longer needed. I have left it for you to remove.

Notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_notes.md`.
