Leg 1 is done. The adjudicated fixes are built and tested, and F1 and F2 are probed but not built. Nothing is committed. The worktree holds a six-file diff, and `src/build.jl` is back to its index state. Probes and their outputs are in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_probes/. Notes are in /Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals_fix_notes.md.

1. THE ADJUDICATED FIXES
- **F4** (`test/test_build.jl`, `:scalar_bound` testset): added `fed(Probed{NoFeedthrough{FloatBound{Float64}}}(), :q)`. It asserts `d.reason === :scalar_bound && d.declared === NoFeedthrough{FloatBound{Float64}}`.
- **F5** (`test/test_linearize.jl`): moved the `BoundedPair`/`Decaying` block above `TimedDecay`'s two-line comment.
- **F6, code map** (`design/code_map.md`, leaves.jl entry): the clause now reads "with its abstract arm, which decides a producer with no walked type on its declaration alone (D-236, D-506)".
- **F6, `retype` docstring** (`src/leaves.jl`): reflowed the paragraph to the file's 80-column width. The words are unchanged.
- **F6, testset names:** they now cite "(§4.3, D-237, D-263, D-506)" and "(§8.2, D-263, D-506)". I put §4.3 in place of §4.4. The rule the first testset asserts is stated in §4.3. §4.4 carries only the remedy that the `:mutable` message names, and the testset does not assert the message.
- **Message arm** (`src/diagnostics.jl`): dropped "too", so it reads "mark the entry `Pinned`, or declare it so that the pinned type satisfies it at every activation (§6.1, §8.2, D-506)". The rendering assertion in `test/test_diagnostics.jl` now pins that whole tail, citations included.
- **Each sentence against each raiser:**
  - A `Pinned` producer and a discrete producer: every sentence is true. A discrete producer is "pinned" by its tier, and both cures build.
  - A root input, under the throwaway check: the payload renders "`in` declares BP{Float64} there". That is false, because a root input declares nothing; its type comes from its concrete consumers. It also drops the "root input" prefix that `WireTypeMismatch` uses. Every other clause holds, and both cures build there (`Pinned{AbstractVector{Float64}}` and `AbstractVector{<:Real}`).
  - My proposed wording for a root input (empty producer path), not built: "`d/q` is declared AbstractVector{T}, which walks with the activation, but root input `in` takes BP{Float64} from its concrete consumers, which pin it, and no type walks from it — mark the entry `Pinned`, or declare it so that the pinned type satisfies it at every activation (§6.1, §8.2, D-506)".
- **F7:** no change.

2. SUBSET AND MUTANTS
- **Routed subset** (sandbox flags, the eleven files): 4598 of 4598 (subset1.log). The prototype had 4597; the extra one is F4's assertion. The Dual sweep is unchanged at 158 covered, 63 skipped, 118 refused.
- **Mutants** (mutants.py, mutants.out). Each was applied alone, and the file was restored from memory afterwards, not by checkout.
  - R22 (`declared = P`): red in build, 579 of 580.
  - T1 ("too" restored): red in diagnostics at test_diagnostics.jl:1524. This is the mutant that names the arm's change.
  - T2 (D-506 dropped from the arm): also red there.

3. F1'S PROBE
- **Newly refused models: 0.** I ran the check as a throwaway edit, with a stderr line at each firing (f1_throwaway.py, f1_throwaway.patch). It reads `_accepts_wire(P_M, P_F, Marker)` on continuous abstract co-consumers, where P_M is the consumer's entry at the marker and P_F the root input's type. The routed subset passed 4598 of 4598 with zero firings, and the examples 344 of 344 with zero firings. I then took the edit back with `git checkout src/build.jl`.
- **Under the check** (f1_root.check.out), the four F1 shapes are refused at nominal and at both activations: `Pinned{BP}` + `AbstractVector{Float64}`, a discrete `BP` + `AbstractVector{Float64}`, `Pinned{FB2}` + `AF{Float64}`, and `Pinned{BP}` + `StaticVector{2,Float64}`. Every firing had a root type with no walked type.
  - These still build at both: a discrete abstract co-consumer, `Pinned{AbstractVector{Float64}}`, `AbstractVector{<:Real}`, and the control (`Pinned{SVector}` + `AbstractVector{Float64}`).
- **The payload at a root input:**
  - path "d", face :q, `producer_path` "", `producer_port` :in (the root face's name, as `WireTypeMismatch` uses it), `leaf` nothing.
  - `declared`: the entry at the marker, which prints as `AbstractVector{T}`.
  - `observed`: the root input's type `BP{Float64}`, taken from its concrete consumer.
  - The refused build carries no structure, since it fails in the wire pass.
- **Today at nominal** (f1_root.today.out): `show` and the descriptor both read these models.
  - `show` prints the routes `in → c/q  pinned by declaration` (or "pinned by tier") and `in → d/q` with no mark.
  - The descriptor's root input has `pinned` true and `pinned_by` [c/q].
  - `pinning_consumers` names `c` alone.
  - At both activations each throws the raw `InternalInvariant`.

4. F2'S TABLE (f2_storage.out, f2b_predicate.out)
Each predicate was swapped into `Redstone` in the probe process only. "Today" is the present predicate; A is the formulation.

| Type | Today | Under A |
|---|---|---|
| SVector, SMatrix, isbits FieldVector | admitted, walks, builds | same |
| mutable FieldVector, MVector, SizedVector over Vector, over MVector, SizedMatrix over Matrix | `:mutable` at "" | same |
| SizedVector over SVector | admitted, but its constructor converts to a Vector, so no value of the type exists; ConformanceFailure `:field_type` at every site | same (isbits) |
| SizedVector over SubArray of Vector | escapes: builds unpinned at nominal, arrives as a SizedVector over a Vector, +80 B/frame; ConformanceFailure at the Dual | `:mutable` at "" |
| SizedVector over SizedVector over Vector | `:scalar_bound`; then `Pinned` fails as ConformanceFailure | `:mutable` at "" |
| SVector{2,Symbol}, SVector{2,non-isbits handle} | admitted, builds (`:handle_at_root` at a root input) | same |
| SVector{2,Real} | admitted, builds and runs | same |
| SizedVector with storage `AbstractVector{Float64}` | escapes like the SubArray row | `:mutable` |

- **A is right on all fifteen types asked.**
- **A wrongly admits** a static array of non-isbits elements over an immutable wrapper.
  - `SizedVector{2,Symbol,SubArray{Symbol,…}}` builds and arrives as `SizedVector{2,Symbol,Vector{Symbol}}`, at about +200 B/frame against the Float64 control.
  - `SizedVector{2,H,SizedVector{2,H,Vector{H}}}` fails as ConformanceFailure, both today and under A.
- **A refuses, arguably wrongly,** a FieldVector with untyped fields (`FVA`) as `:mutable`. It is not stored in a mutable type, but its boxed fields allocate 32 B/frame more than the typed one. Whether that falls under the rule is a reading question, and the "mutable" message would mislead there.
- **A better predicate, B':** a concrete static array is stored-mutable when it is mutable, or when it is not isbits and some field holds anything but its elements. "Its elements" means the element type, a tuple of it, or a static array of it stored the same way, recursively.
  - B' agrees with A on all fifteen types and on FVA. It also refuses the two wrapper types A misses, and it admits SVector{2,Real}.
  - It costs a four-line recursive helper where A is one line.
  - I recommend B' if the rule's wording is to hold for every element type. A is enough if the non-isbits wrappers can stand as a recorded limit.

5. NOT SETTLED BY THE RULINGS
- **The root-input message arm.** If F1 lands as proposed, the wording above is needed. It would be either a third branch on `isempty(d.producer_path)` or a reworded shared arm.
- **F3's test after F1.** A refused F1 model carries no structure, so F3's test of `pinning_consumers`' abstract arm must use a model that builds, such as `AbstractVector{<:Real}` or a discrete abstract co-consumer.
- **An inconsistency in that arm** (f3_pinning.out). A `Pinned{AbstractVector{Float64}}` or discrete `AbstractVector{Float64}` co-consumer is listed as pinning at a root input that walks (SVector: ["c","d"]). It is not listed at a root input with no walked type (BP: ["c"]). So `show`'s marks and the descriptor's `pinned_by` differ between the two cases.
- **Out of scope, noted only.** SVector{2,Real} builds and runs today, allocating about 128 B/frame more than the Float64 control from boxed elements. That is an abstract element type, not a storage question.
