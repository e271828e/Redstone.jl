Last delta at 8f16d269: D1 to D3 are fixed, and the gate and examples pass. I found one message that misreads a contrived type, two missing tests and one comment line to reflow. My worktree is clean, detached at 8f16d269, and I removed nothing.

## Findings

**L1. Docs error, low; question for the user.** The new message direction is chosen by whether the entry walks, and it calls every producer in that direction "a type that does not follow the scalar". One shape contradicts that.
- **Shape:** a producer that walks, but whose supertype fixes the scalar, such as `struct Q{T} <: AbstractVector{Float64}`.
- **What renders:** fed to `AbstractVector{Float64}`, on a wire or at a root input, it reads "`a/o` declares Q{T} there, a type that does not follow the scalar". `Q{T}` does walk; it is its supertype that stays at `Float64`.
- **Docs:** D-506 dropped the sentence that recorded this as D-236's mixed-case limit. Appendix C now says this direction's producer "does not follow the scalar", which `Q` contradicts.
- **What I'd do:** restore the limit in one sentence, or ask the user. The type is contrived, and the refusal itself is right.
- **Probe:** p09_last.out, renderings 9 and 10.

**L2. Missing test.** My mutant E1 survives. It drops `_entry_walks`' `Vararg` arm, and no test reads an entry such as `Tuple{Vararg{T}}`. A direct `_entry_walks` assertion would pin it.

**L3. Missing test.** My mutant E4 survives. It stops `_entry_walks` from recursing into parameters, and no test has a marker nested two levels down, as in `AbstractVector{SVector{2,T}}`. Such a shape is reachable: a non-parametric `struct PP <: AbstractVector{SVector{2,Float64}}` feeding that entry would render the old arm under E4. One assertion would pin it.

**L4. Nit.** The comment above `pinning_consumers` (src/build.jl:539-540) was not reflowed; one line runs to about 95 characters.

**Pre-existing, outside this delta.** An unpinned `Union` or `UnionAll` entry fed by a walking producer still gets the old arm's "remove the entry's `Pinned`". That direction is right, but the entry carries no `Pinned` (p09, renderings 7 and 8).

## `_entry_walks` misjudgments (p09)

None among the entries that reach it.
- A `Union` reads false. `retype` never puts the marker inside one, so that is right.
- A `UnionAll` (`AbstractVector{<:Real}`) reads false, which is right.
- `Tuple{Vararg{T}}` and `Tuple{Vararg{T,2}}` read true, and `Tuple{Vararg}` reads false.
- An entry under `NoFeedthrough` arrives stripped (rendering 11).
- `AbstractVector{SVector{2,T}}` and `Type{T}` read true.

## The four renderings at their raisers (p09, renderings 1-4)

- **Wire, pinned `BP`:** correct.
- **Root input, pinned `BP`:** correct.
- **Root input `Pt`:** correct. It says "takes Pt from its concrete consumers"; the false "which pin it" is gone.
- **Wire `Pt`:** correct.

The old arm stays right for a concrete `Pinned` entry and for `Pinned{AbstractVector{Float64}}` (renderings 5 and 6).

## Mutants

All in probes/mutants5.out, with M0 green.
- E2, `P === Marker` dropped: red.
- E3, the message ignoring whether the entry walks: red.
- E1, the `Vararg` arm dropped: survives. A missing test (L2).
- E4, no recursion into parameters: survives. A missing test (L3).
- E5, `leaf === nothing` dropped: survives. Acceptable as equivalent: a concrete entry's `declared` is a leaf type with no marker.

## Totals

- **Gate:** 11675 of 11675 at 8f16d269, Julia 1.13.3, sandbox flags, 11m06s (probes/gate3.log).
- **Examples:** 344 of 344 (probes/examples3.log).

## Checked and sound

- **D1:** fixed. The direction is chosen by the entry, the `Pt` (and `Pose3`) root and wire read the new direction, and the test file pins both shapes.
- **D2:** the amended docs state the test the code applies:
  - §8.2's pinning sentence;
  - D-506's third bullet and the Rationale paragraph on where the two tests part, which now counts `Union` in the limit;
  - the code map's sentence.
- **D3:** pinned by the `Pose3`/`PoseOut` cases at nominal and at both activations.
- **The rest of the amended docs:** Appendix C's entry, the Rationale paragraph on a type with no scalar parameter, and the code map's diagnostics sentence all match the code, apart from L1.
- **The other increment (6d9f7c47):** I read it only where it meets this one. The gate passes with `_stored_mutable` gone.

Probes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_probes/` (p09_last, mutants5, gate3, examples3). Notes are appended to `/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_notes.md`.
