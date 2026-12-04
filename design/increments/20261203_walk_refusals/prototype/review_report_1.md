Cold review of 9681d307 (the walk refusals). I found one defect, one gap in the storage check, two missing tests, and some small docs and tidiness issues. The gate passes 11645 of 11645 and the examples 344 of 344. Of the builders' sixteen mutants, all are red; of my ten, four are red and six survive (two are missing tests, four are acceptable). The first build is unchanged within noise.

Worktrees: both are clean. I added the second scratch worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_parent`, detached at 251bc963, with the root Manifest copied in. It is still there. Probes and their outputs are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_probes/`. Notes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_review_notes.md`.

## 1. Findings, most severe first

**F1. Defect, with a docs error and a question for the user. A root input that cannot follow the scalar, fed to an abstract co-consumer that walks, still fails raw at the Dual.**
- **Setup:** a root input whose type has no walked form, for example `BP{T<:AbstractFloat} <: FieldVector{2,T}`. It has a consumer that pins it (`Pinned{BP{Float64}}`, or a discrete `BP{Float64}`) and a continuous co-consumer with an abstract entry parameterized on the scalar (`AbstractVector{Float64}`, `StaticVector{2,Float64}`, or `AF{Float64}` over a bounded `FB2 <: AF`).
- **At nominal:** the model builds.
- **At `(Float64, ProbeDual)`:** it throws a raw `InternalInvariant`. The text is "probe input `d/q`: BP{Float64} at an entry declaring AbstractVector{Dual…}, which the structure step admitted". It comes from `_probe_input` (src/build.jl:1662).
- **Cause:** `_root_input_cell` (build.jl:533-537) returns the declared type when no type walks. `_accepts_wire` then refuses that type at the abstract entry. This is correct, because no lift exists. But nothing in the structure step checks the root's abstract co-consumers against the walk clause. `_check_wires` (build.jl:930-950) runs only the Float64 bound clause for them.
- **On the parent:** the same models threw a raw `TypeError` from `retype` (probes/p02_root_abstract.parent.out). So the commit moves the raw throw to another place rather than removing it. It also contradicts D-506's "no site that retypes throws" in spirit.
- **The wire analogue is refused:** at the same commit it is refused as `WalkingFaceAtFrozenEntry` at nominal too (p02). So wire and root disagree, both on the outcome and on the activation where the problem appears.
- **Docs side:**
  - Spec §8.2 (line 3283-3286) says "The build has refused every entry that would walk it (below), so each concrete entry left among its consumers pins it". An abstract entry also walks, and nothing refuses it.
  - D-506's Position bullet 3 and R3's first site make the same omission.
  - The comment in `pinning_consumers` (build.jl:556-558), "an abstract co-consumer takes the declared type", describes the very path that then throws.
- **Workaround:** `Pinned` on the abstract co-consumer builds (p07).
- **Proposed change:** in `_check_wires`'s root-input loop, on the continuous tier, refuse an abstract co-consumer when `_accepts_wire(P_M, P_F, Marker)` fails, as `WalkingFaceAtFrozenEntry` with `producer_path = ""` (the new message arm already fits). Then amend the spec sentence and D-506 to name abstract consumers.
- **Question for the user:** whether that is the ruling they want, or whether the root case should be refused differently.
- **Evidence:** p02_root_abstract.jl/.out, p02_root_abstract.parent.out, p07_cures.out.

**F2. Defect, a gap in S1 change 2: the storage check reads one level only.**
- **The code:** `_stored_mutable` (src/leaves.jl:93-94) tests `any(ismutabletype, fieldtypes(P))` on the static array's direct fields. A static array whose storage is an immutable wrapper around a mutable type escapes.
- **`SizedVector{2,Float64,SubArray{Float64,1,Vector{Float64},…}}`:**
  - `mutable_position` returns `nothing`, and `_walked_type(Marker, ·)` succeeds. It yields a nonsense `SubArray{T,…,Vector{Float64}}`, which the bound admits.
  - These all build: the unpinned wire at nominal, the `Pinned` wire at both activations, and the discrete wire at both.
  - At run, a consumer that declares this type receives a `SizedVector{2,Float64,Vector{Float64}}`, a different type. Each frame allocates 80 B more than a Float64 control. This is the "allocates a `Vector` at every gather" hole D-506 says it closes (p04_storage_escape.out).
- **`SizedVector` over a `SizedVector` over a `Vector`:**
  - It is refused as `:scalar_bound`, whose message names `Pinned` as the cure. With `Pinned` it then fails as `ConformanceFailure :field_type`.
  - So the message's cure misleads here.
  - D-506's "`Pinned` … cures every case" is false for it (p03_storage.out lines 211-224, p04).
- **The spec's rule:** §4.3 says "a static array stored in a mutable type". These types are stored in one, two levels down.
- **Proposed change:** read the storage recursively. One option is to recurse `_stored_mutable`/`_mutable_position` into the non-element fields of a concrete static array. I did not prototype this.
- **Severity:** lower than F1, since these types are exotic. Still, it contradicts the rule's own wording.

**F3. Missing test (my mutant R19 survives). `pinning_consumers`' arm for an abstract co-consumer of a root input with no walked type is unpinned.**
- Replacing `isconcretetype(input_type)` with `true` at build.jl:560 survives all of test_build, test_show, test_descriptor and test_linearize (probes/mutants_wide.out).
- Such a model is buildable only at nominal today (F1), and there it is read by `show` and the descriptor.
- This test should land with F1's fix.

**F4. Missing test (my mutant R22 survives). The `:scalar_bound` payload's `declared` is "the entry as written", but no test separates `written` from `P`.**
- Changing `declared = written` to `declared = P` (assembly.jl:817) survives test_build whole and test_diagnostics.
- A `NoFeedthrough{FB{Float64}}` entry separates the two: p05 shows `declared=NoFeedthrough{FB{Float64}}`.
- One assertion would pin it.

**F5. Defect, small: a misplaced fixture block in test/test_linearize.jl:65-80.**
- The new `BoundedPair`/`Decaying` block was inserted between `TimedDecay`'s two-line comment ("A continuous component whose derivative reads the clock…") and `struct TimedDecay`.
- That comment now heads the wrong fixture.
- Move the block above the comment.

**F6. Docs errors, small:**
- **Code map, `src/leaves.jl` entry:** "`_accepts_wire`, with its abstract arm, which refuses a producer with no walked type". The arm still admits such a producer when `V <: P` (leaves.jl:420; test_leaves asserts `_accepts_wire(AbstractMatrix{Float64}, Diagonal{…}, D8)`). Suggested wording: "decides a producer with no walked type on its declaration alone".
- **`retype` docstring (leaves.jl:301):** the line "which `_walked_type` reads as no walked type. The marker is not this walk's business: `retype_entry` strips it at" runs to about 113 characters and was not reflowed.
- **D-263 annotation:** "An entry whose parameters a bound keeps from following the scalar is refused unless `Pinned` keeps it as declared". It omits the discrete tier, which is never refused (p05: DC and DE build).
- **Testset names:** they cite "(§4.4, D-237, D-263)" and "(§8.2, D-263)". Neither cites D-506, though the record's section 13 says they do ("(§4.3, D-506)", "(§8.2, D-506)").
- **New `WalkingFaceAtFrozenEntry` arm:**
  - Its message cites "(§6.1, §8.2)" without D-506, unlike the `:scalar_bound` arm.
  - "mark the entry `Pinned` too" reads oddly when the producer is discrete. That producer is pinned by tier and was never marked (p06). The cure still works (p07).

**F7. Question for the user, low: the `:scalar_bound` message wording.**
- It says "the scalar a `Float64` parameter takes at another activation". It is raised on a Float64-only build too, by R4.
- On a type whose bound sits on a non-scalar parameter (`WA{A<:AbstractVector{Float64}}`), the "widen it to `Real`" clause does not apply. It is hedged by "where … the bound only narrows that parameter".
- Both sentences are true as hedged. I flag them only as a reading question (p06).

## 2. The sweep (src/ and ext/; ext/ has no call)

| Site | Call | Why it cannot throw, or how it does |
|---|---|---|
| assembly.jl:812 | `_walked_type(Marker, P)` | catches the `TypeError`; P is checked `isa Type` above |
| build.jl:42 | `retype_value(T, x_init)` | state is Float64 or an SArray of Float64, enforced by `check_state_leaves` in the structure walk; p01 and p05 show bounded struct, FieldVector and custom-Real states refused as `IllegalStateLeaf` |
| declare.jl:837 (`contract_at`, via `declared_at`) | `retype_entry(S, P)` | at Float64 it rebuilds identical parameters; at Marker (wire pass, build.jl:891) every unpinned continuous entry has passed the walk's check, Pinned yields P, discrete reads `_unmarked`; at ProbeDual (`pinning_consumers`) the structure is past the walk (R4) |
| build.jl:533 `_root_input_cell` | `_walked_type` | no throw, but F1: the declared type it returns then fails `_probe_input` |
| build.jl:551/561 `pinning_consumers` | `_walked_type`, `_accepts_wire` with a non-nothing type | cannot throw |
| build.jl:903, 911, 943 | `_accepts_wire` | the abstract arm goes through `_walked_type` |
| build.jl:1662 `_probe_input` | `_accepts_wire` | does not throw itself, but returns false for F1's models, so the build throws a raw `InternalInvariant` |
| linearize.jl:546 (read cursor) | `retype(T, P)` | P is a state type (Float64 or SArray of Float64), behind `_check_seedable` |
| linearize.jl:565, 570 | `_walked_type`, `pinning_consumers` | cannot throw; the invariant at 573 holds, since nothing never equals the cell type and pinning is non-empty (test pinned) |
| leaves.jl:421 | `_accepts_wire` → `_walked_type` | cannot throw |
| leaves.jl `_accepts` | none | decides by a parallel parameter walk and constructs no type |
| diagnostics.jl:480 | `_walked_type(Marker, d.observed)` | at its one raiser `observed` is `V_M`, a Type, when `leaf === nothing`; a hand-built payload with a non-Type `observed` would raise a `MethodError` (only tests build one, with Types) |
| descriptor.jl:182, show.jl:93 | `pinning_consumers` | as above |

## 3. Mutants (probes/mutants.py, mutants.out, mutants_wide.out)

- **Builders' M1-M16:** all red on 9681d307, with M0 green.
- **Mine, red:**
  - R17, dropping `walked_type === nothing && return P_F`.
  - R24, dropping the `_walked_type(observed)` test from the message arm.
  - R33, dropping `V <: P && return true` in `_accepts_wire`.
  - R34, a root cell of `Any` for nothing.
- **Mine, surviving, missing tests:**
  - R19 (F3).
  - R22 (F4).
- **Mine, surviving, acceptable:**
  - R21, catching every exception in `_walked_type`: no non-TypeError failure of `retype` is known.
  - R23, dropping `d.leaf === nothing`: under the current raisers, a concrete entry never meets a producer with no walked form, so the guard is redundant.
  - R26, ProbeDual as the walk's witness: this is R4's accepted limit, and the two scalars agree on every known type.
  - R32, `all` for `any` in `_stored_mutable`: every storage-backed static array has one storage field.

## 4. Totals

- **Gate:** 11645 of 11645 on 9681d307, Julia 1.13.3, sandbox flags, 11m25s (probes/gate.log).
- **Examples:** 344 of 344 (probes/examples.log).
- **First build:** Longitudinal at `(Float64, ProbeDual)`, fresh process, `--startup-file=no`, runs interleaved (probes/firstbuild.out).
  - Commit: 1.104, 1.114 and 1.201 s (mean 1.140).
  - Parent: 1.099, 1.165 and 1.141 s (mean 1.135).
  - The 5 ms difference is well inside the run-to-run spread of about 100 ms.

## 5. Checked and sound

- **Storage check:** `SizedMatrix` over a `Matrix`, `SizedVector` over an `MVector`, and a mutable `FieldVector` are `:mutable` at "" at a wire, a root input and a Pinned root input, at nominal and at both activations, and at "[1]" inside an SVector. In a struct field or a non-isbits Tuple or NamedTuple they are opaque handles by D-237 (p03).
- **`:scalar_bound`:** raised at:
  - a port, a face, a NoFeedthrough face and a root consumer's face;
  - an output alone;
  - two levels down (SVector, NamedTuple, Tuple);
  - a bound on a non-scalar parameter and a bounded custom Real;
  - at nominal and at both activations alike.

  Pinned and NoFeedthrough{Pinned} build, and discrete consumers and producers build (p05). No regression at nominal against the parent, where the same models threw a raw `TypeError` (p05_bound.parent.out).
- **Messages:** every sentence of both new arms renders correctly at each raiser, including the discrete producer and the NoFeedthrough entry (p06). Both cures of each message build, and a widened bound walks to a `BPW{Dual}` cell (p07).
- **Docs against code:** the spec's §4.3, the §8.2 passages and Appendix C's two entries match the code, apart from F1, F2 and F6. So do D-506's other bullets, the D-236 annotation, and the code map's other entries.
- **Naming and rules:** no collisions with function names; the testset names do state a property.
- **A failed build's structure:** a `:scalar_bound` failure carries `structure = nothing`, so `pinning_consumers` never meets an entry that was refused.

## 6. Not reached

- I did not run the gate on the parent; I relied on the builders' baseline.
- I prototyped no fix for F1 or F2, so their test counts and costs are open.
- I did not probe `show` or descriptor output for a nominal build of F1's model.
- I did not read the builders' reports in `prototype/`, beyond the mutant script and its output.
- I did not probe the linearize `u` tap with a discrete consumer of a root input that has no walked form.

