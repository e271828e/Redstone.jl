D1 to D3 are fixed: the message now picks its direction by whether the entry walks, and it reads true at all four raisers. Every run is green, all fourteen mutants are red, and the patch applies to 2409fe50. Nothing is committed.

**Per file**
- **`src/diagnostics.jl`:**
  - The new helper `_entry_walks(P)` holds when the marker scalar sits among the declared entry's parameters, which is where `retype` puts it. It enters Vararg.
  - The new direction is taken when `d.leaf === nothing && _entry_walks(d.declared)`. It no longer reads the producer, and no payload field is added.
  - The new wording replaces "pinned, and no type walks from it" and "from its concrete consumers, which pin it, and no type walks from it". The kind's docstring and the comment above `message` are reworded to match. Where the entry is frozen, the old direction's text is unchanged.
- **`src/build.jl` (`pinning_consumers`):** the header and the site comment now say "refuses its own declaration retyped to `T`". The site comment names the `Union` beside the bounded abstract entry in the limit.
- **`design/code_map.md`:**
  - The `pinning_consumers` sentence now ends: "and an entry pins it when the entry refuses its own declaration retyped to the activation's scalar (D-506)."
  - The diagnostics sentence describes the arm "chosen off the payload by whether the entry walks", with the root branch.
  - The leaves.jl sentence no longer lists the message as a reader of `_walked_type`.
- **`test/test_build.jl`:**
  - The `Pose3` root input (from `fixtures.jl`) with an `AbstractVector{Float64}` co-consumer joins the refused shapes, at nominal and at both activations, with kind and payload.
  - The `PoseOut` → `AbstractVector{Float64}` wire is checked with its payload, which renders in the new direction.
  - The two cures build at both activations with a `Pose3` root input as well.
  - The testset name and its comments use the code's pinning test.
- **`test/test_diagnostics.jl`:** both branches render for a `Diagonal` and for `Pose3`, and the frozen-entry rendering stays.

**The four renderings** (d1_messages.out; the type prints with its probe module)
1. Pinned bounded type on a wire: "`b/q` is declared AbstractVector{T}, which walks with the activation, but `a/o` declares Main.D1.BP{Float64} there, a type that does not follow the scalar — mark the entry `Pinned`, or declare it so that this type satisfies it at every activation (§6.1, §8.2, D-506)"
2. `Pose3` on a wire: "`b/q` is declared AbstractVector{T}, which walks with the activation, but `a/o` declares Main.D1.Pose3 there, a type that does not follow the scalar — mark the entry `Pinned`, or declare it so that this type satisfies it at every activation (§6.1, §8.2, D-506)"
3. Bounded root input pinned by a consumer: "`d/q` is declared AbstractVector{T}, which walks with the activation, but root input `in` takes Main.D1.BP{Float64} from its concrete consumers, a type that does not follow the scalar — mark the entry `Pinned`, or declare it so that this type satisfies it at every activation (§6.1, §8.2, D-506)"
4. `Pose3` root input: "`d/q` is declared AbstractVector{T}, which walks with the activation, but root input `in` takes Main.D1.Pose3 from its concrete consumers, a type that does not follow the scalar — mark the entry `Pinned`, or declare it so that this type satisfies it at every activation (§6.1, §8.2, D-506)"

**Sentence check at each of the four raisers**
- "declared …, which walks with the activation": true, because the branch is now chosen by exactly that.
- "`a/o` declares X there" (wires) and "root input `in` takes X from its concrete consumers" (root inputs): true. The root input's type is the first concrete consumer's entry.
- "a type that does not follow the scalar": true for both kinds. The bounded type has no walked form, and `Pose3` has no scalar parameter.
- Both cures, `Pinned{AbstractVector{Float64}}` and `AbstractVector{<:Real}`, build at both activations at all four raisers.

**Totals, under the sandbox flags**

| Run | Result | `Dual` sweep |
|---|---|---|
| Routed subset (subset4.log) | 4651 of 4651; build 630, diagnostics 1173 | 158 covered, 63 skipped, 118 refused |
| Gate (gate4.log) | 11699 of 11699, 11m41s | 158 covered, 63 skipped, 118 refused |
| Examples (examples4.log) | 344 of 344 | — |

**Mutants** (mutants4.py, mutants4.out): all fourteen are red.
- D1, the producer-based condition restored: red, two failures at test_diagnostics.jl:1527 and :1536, the `Pose3` renderings.
- My seven: R22, T1, T2, C1, C2, P1, P2, all red. T1's pattern was moved to the new text.
- The reviewer's: N1, N3, N4, N5, N6 and N8 are red, and R22 is red as above. That makes seven reviewer mutants red. Its eighth, N2, is the equivalent survivor its report accepts, and I did not rerun it.

**Patch:** /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_probes/walk_refusals_fix2.patch
- 230 lines, five files, 71 insertions and 50 deletions.
- Files: `design/code_map.md`, `src/build.jl`, `src/diagnostics.jl`, `test/test_build.jl`, `test/test_diagnostics.jl`.
- `git apply --check` passes on a clean export of 2409fe50.

Notes are in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_notes.md.
