Both message changes are built in the worktree, and the routed subset passes. Neither the rebase nor the gate has run yet.

MESSAGES, rendered whole from real builds (/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/w10_messages.out):

1. `:scalar_bound` at an `AbstractFloat` bound (`FB{T<:AbstractFloat}`):
"`c`: input face `q` declares Main.W10.FB{Float64}, which the leaf walk cannot retype: a bound among its type parameters refuses the scalar a `Float64` parameter takes at another activation — where the type is your own and the bound only narrows that parameter, widen it to admit any `Real` and the entry walks, which keeps the derivative through the port; otherwise mark the entry `Pinned`, which keeps the type as declared at every activation (§8.2, D-263)"

At the coupled handle `BT{Float64, Vector{Float64}}` the text is the same, with that type named in place of `FB{Float64}`.

2. `WalkingFaceAtFrozenEntry`, the new arm:
"`b/q` is declared Main.W10.AbstractBT{T}, which walks with the activation, but `a/o` declares Main.W10.BT{Float64, Vector{Float64}} there, pinned, and no type walks from it — mark the entry `Pinned` too, or declare it so that the pinned type satisfies it at every activation (§6.1, §8.2)"

- The arm is chosen by `d.leaf === nothing && _walked_type(Marker, d.observed) === nothing`. It adds no payload field.
- The kind's docstring line now reads: "a walking producer leaf feeding a pinned entry leaf of a continuous consumer, or a pinned producer no type walks from feeding an abstract entry that walks".
- The existing arm's text is unchanged. An assertion pins it for an abstract entry fed by a walking producer.

SENTENCE CHECK, `:scalar_bound`:
- "cannot retype: a bound among its type parameters refuses the scalar a `Float64` parameter takes at another activation". FB: true, `T<:AbstractFloat` refuses `Marker` and the Dual. BT: true, `A<:AbstractVector{T}` refuses `T` once `T` walks and `A` stays `Vector{Float64}`.
- "where the type is your own and the bound only narrows that parameter, widen it to admit any `Real` and the entry walks, which keeps the derivative through the port". FB: true, `FB{T<:Real}` retypes to `FB{Dual}`. BT: true because the condition does not hold there, so nothing is claimed. The bound is on `A` and ties it to `T`, which is more than narrowing `T`, and widening is no cure. A library type such as `SizedVector` fails "your own" in the same way.
- "otherwise mark the entry `Pinned`, which keeps the type as declared at every activation". True at both. The tests build `Pinned{BoundTable}` on both ends and a `Pinned{FloatBound}` root input at both activations.

SENTENCE CHECK, `WalkingFaceAtFrozenEntry`:
- "declared AbstractBT{T}, which walks with the activation": true. The arm is reached only when the abstract entry fails at the marker, and an entry with no walking parameter equals its Float64 form, which the bound clause has already accepted.
- "`a/o` declares … there, pinned": true. An unpinned continuous producer with no walked type is refused at the walk as `:scalar_bound`, so the producer here is pinned by `Pinned` or by tier.
- "no type walks from it": true by the arm's condition.
- Cure "mark the entry `Pinned` too": true. `Pinned{AbstractBT{Float64}}` yields an entry that contains the producer at every activation.
- Cure "declare it so that the pinned type satisfies it at every activation": true. For example, the UnionAll `AbstractBT`.

MUTANTS (/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/mutants2.out), each applied and seen red:
- M15, the new `WalkingFaceAtFrozenEntry` arm removed: red, 1 failed in test_diagnostics.
- M16, the widening clause removed from `:scalar_bound`: red, 1 failed in test_diagnostics.

SUBSET under the sandbox flags (declare assembly build diagnostics leaves show descriptor readers conditions trim linearize): 4597 of 4597. Dual sweep 158 covered, 63 skipped, 118 refused at nominal. The patch is refreshed at /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/walk_refusals.patch (490 lines, equal to `git diff`). Notes milestone 7 is in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_notes.md.

CHANGES TO THE PROPOSED DOCS WORDINGS:
- Appendix C, `:scalar_bound` gloss becomes: "`:scalar_bound` (a walked entry whose type parameters a bound keeps from following the scalar; widening the bound to any `Real` lets the entry walk where the type is the author's own, and `Pinned` keeps it as declared, [D-506][d-506])".
- Appendix C, `WalkingFaceAtFrozenEntry` entry: add a sentence. "It is raised the other way too, where a pinned producer that no type walks from feeds an abstract entry that walks ([D-506][d-506]). The message then names the entry `Pinned`, or an entry the pinned type satisfies at every activation, as the cures."
- §8.2's `:scalar_bound` paragraph: after "`Pinned` keeps such an entry as declared." insert "Where the type is the author's own and its bound only narrows the parameter, widening the bound to any `Real` lets the entry walk instead, keeping the derivative through the port."
- Log D-506: the fourth Position bullet becomes "A pinned producer with no walked type, feeding an abstract entry, is decided on its declaration alone, and the wire is refused as `WalkingFaceAtFrozenEntry`, whose message names that direction." "Amends D-236 and D-263." stands. D-236 takes an annotation: "Annotation (2026-12-03): where no lifted form of a pinned producer exists, the abstract arm decides on the declaration alone, and its refusal names the direction (D-506)." The Rationale adds one sentence: "The message names two cures, since widening a bound the author owns keeps the derivative that `Pinned` drops."

CONTEXT: about 390k, so the rebase and its gate will not both fit under the 450k stop. Please give the rebase to a successor. Its inputs: the patch above, the notes file, mutants.py and the probes folder. My build.jl hunks touch `_root_input_cell`'s first lines and `pinning_consumers`; my assembly.jl hunk is the per-entry loop's `:nested_marker`/`:scalar_bound` branch, which the other session's assembly.jl fix may meet.

