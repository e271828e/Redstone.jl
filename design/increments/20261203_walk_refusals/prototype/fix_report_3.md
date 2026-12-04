Leg 3 is done. Items 3 and 4 are built, every gate and mutant came back clean, and the patch is written. The worktree is at 9a0a4290 with the patch applied and nothing committed. Notes are in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_notes.md.

**Item 3, R (`src/build.jl`, `pinning_consumers`)**
- One expression covers both kinds of root input. The candidate is the root input's walked type; where none exists, it is the entry's own walk.
  ```julia
  candidate = walked_types[k] !== nothing ? walked_types[k] :
              _walked_type(T, declared_at(u_types, entry.instance, entry.tier)[face])
  pins = candidate === nothing || !_accepts_wire(input_type, candidate, T)
  ```
- **The walking case is unchanged.** Where a walked type exists, `candidate` is that type and `pins` is the old walking test.
- **Where no type walks from the root input:** the entry's own walk is read from its `Float64` entry, markers stripped.
  - A concrete `Pinned` or discrete entry of the bounded type has no walk, so it pins.
  - `Pinned{AbstractVector{Float64}}` and a discrete `AbstractVector{Float64}` refuse their own walk to `AbstractVector{T}`, so they pin.
  - `AbstractVector{<:Real}`, with any marker or tier, admits its own walk, so it does not pin.
  - `AbstractVector{<:AbstractFloat}` admits its own walk too, so it is not named. That is the recorded limit.
- The comment at the site says this and cites D-506. The function's header comment gains the second clause, and its Design line gains D-506.

**Item 4, F3's test (`test/test_build.jl`)**
- It lives in leg 2's testset, renamed "an abstract co-consumer that walks a root input no type walks from is refused as on a wire, and a consumer pins it when its own entry refuses to walk (§8.2, §13.9, D-506)".
- On `cofed(PinnedProbed{FloatBoundPair{Float64}}(), co_consumer)` it reads both `pinning_consumers` directly and the descriptor's `pinned_by`:
  - `Pinned{AbstractVector{Float64}}`: c and d named.
  - discrete `AbstractVector{Float64}`: c and d named.
  - `AbstractVector{<:Real}`: c alone.
  - `AbstractVector{<:AbstractFloat}`: c alone, with a comment citing D-506 for the limit.

**Item 3 of your message:** no tier or `Pinned` test was added to the new check, and the comment at the site stays. The wire-direction message at a root input that walks has no test.

**Code map sentence (`src/build.jl` entry, `pinning_consumers` bullet):** "A root input no type walks from keeps its declared type in `_root_input_cell`, and an entry pins it when the entry refuses to walk itself, by `Pinned` or by its tier (D-506)."

**Totals, all under the sandbox flags**

| Run | Result | `Dual` sweep |
|---|---|---|
| Routed subset (subset3.log) | 4634 of 4634; build 615 | 158 covered, 63 skipped, 118 refused |
| Gate (gate.log) | 11682 of 11682, 11m56s | 158 covered, 63 skipped, 118 refused |
| Examples (examples.log) | 344 of 344 | — |

**Mutants (mutants3.py, mutants3.out):** all seven are red, each applied alone to its routed file.

| Mutant | Change | Verdict |
|---|---|---|
| R22 | `declared = P` in the `:scalar_bound` payload | red |
| T1 | "too" restored in the message | red |
| T2 | D-506 dropped from the message | red |
| C1 | root-input check removed | red, 1 errored |
| C2 | root branch of the message removed | red |
| P1 | R19's successor: the entry's own walk replaced by `nothing`, so every consumer pins where no type walks | red, 4 failed |
| P2 | concrete-only arm restored | red, 4 failed |

The tier and `Pinned` mutants do not exist, since those tests were left out by ruling.

**The patch**
- /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_probes/walk_refusals_fix.patch: 357 lines, seven files, 128 insertions and 46 deletions.
- Files: `design/code_map.md`, `src/build.jl`, `src/diagnostics.jl`, `src/leaves.jl`, `test/test_build.jl`, `test/test_diagnostics.jl`, `test/test_linearize.jl`.
- `git apply --check` passes on a clean export of 9a0a4290, and in reverse on the worktree.

Nothing is left open.
