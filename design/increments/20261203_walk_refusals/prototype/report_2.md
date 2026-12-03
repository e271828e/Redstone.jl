Two checks, with nothing changed in the worktree; 10 files modified, as before. One script: /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_probes/w09_state_and_frozen.jl. Output beside it: `.out` is my tree, `.tip.out` is 8f757f2b, run on the same worktree under `git stash`.

1. THE STATE SITE: the same named diagnostic at the tip and on my tree, no raw throw.
Each store is `x_init = (x = value,)` on a continuous component, built at (Float64, ProbeDual):

| store | tip | my tree |
|---|---|---|
| a `SizedVector{2,Float64,Vector{Float64}}` | `IllegalStateLeaf :wrapper` | `IllegalStateLeaf :wrapper` |
| `FloatBound{Float64}` (spelled `FB` in the probe) | `IllegalStateLeaf :wrapper` | `IllegalStateLeaf :wrapper` |
| `BoundTable{Float64,Vector{Float64}}` (spelled `BT`) | `IllegalStateLeaf :wrapper` | `IllegalStateLeaf :wrapper` |

The state vocabulary refuses all three before `retype_value` reaches them. My item 7 can close: it needs no pending bullet.

2. `WalkingFaceAtFrozenEntry` AT MY NEW RAISER: the message is false there.
The probe builds the case test_build.jl:1062 pins: a `Pinned` handle producer feeding an abstract walking entry, under the probe's own names. The whole message, from w09's `.out`:
"`b/q` is declared Main.W09.AbstractBT{T}, frozen, but `a/o` declares Main.W09.BT{Float64, Vector{Float64}} there, which walks with the activation — remove the entry's `Pinned` if the consumer promotes; feed it from a non-walking source if the freeze is genuine"
At the tip the same model is a raw `TypeError`.

Sentence by sentence:
- "`b/q` is declared AbstractBT{T}": true. The marker prints as `T`.
- "frozen": false. The entry is the side that walks.
- "`a/o` declares BT{Float64, Vector{Float64}} there": true.
- "which walks with the activation": false. The producer is pinned, and no type walks from it.
- "remove the entry's `Pinned` if the consumer promotes": false. The entry has no `Pinned`.
- "feed it from a non-walking source if the freeze is genuine": false. The source already walks nowhere, and nothing at the entry is frozen.

Does any existing raiser have the same direction (a pinned producer into a walking entry)? No. The kind's only raiser is `_check_wires`' walk clause. `_walking_leaf`'s comment lists its two failures, and both are a walking producer into a frozen entry: a `Marker` in V_M where P_M has `Float64`, or an opaque leaf the producer walks and the entry pins. A pinned producer into a walking entry was always admitted:
- at a concrete entry, by `_accepts`' upward embedding;
- at an abstract entry, by the lifted candidate.
The one exception on paper is D-236's recorded limit, a mixed abstract entry. D-236 records it with no known instance, so no raiser existed.

Smallest remedy proposed, not built: keep the refusal, since it is D-236's definition (no embedding exists), and give it a true message.
- Option 1: a message arm, taken where the entry is abstract (`leaf === nothing`) and `_walked_type(Marker, observed) === nothing`. It would say the entry walks, while the producer is pinned and no type walks from it, so the entry must be marked `Pinned` too, or be declared so that the pinned type satisfies it at every activation.
- Option 2: raise it as `WireTypeMismatch` with that wording, if the coordinator prefers a kind whose name does not say "frozen entry".

