REPORT: prototype of "the framework calls no constructor of a type it does not own"

I stopped at the coordinator's 400k reading, short of the full plan. The worktree `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors` is detached at 9681d307 with nothing committed. Its `git diff` touches 9 files: 382 insertions, 557 deletions. Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`. Probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/`. The docs wordings are also drafted in that folder, in `s08_docs_wordings.txt`.

## 1. The readings

**R1. The store takes no array arm.** One of the two readings under test.
- Seam: how the walk treats a static array.
- Reading taken: a static array is a struct to the walk. Its one field is a tuple, so an `SArray`'s leaves are its elements in index order. The StaticArray arms of `nleaves`, `leaf_types`, the four rebuild and flatten builders, `_leaf_values` and the position walk are gone. `leaf_names` and the position walk keep the `SArray` index spelling through `_named_parts`. The chain's array method is narrowed to `SArray`, so a `FieldVector` is a struct with no method and misses.
- The three points the record left to read:
  - **The malformed `SArray`.** `SArray{Tuple{3},Float64,1,4}` has 4 leaves but 3 names. `reconstruct` builds a malformed value from it in silence. The chain's `SArray` method throws StaticArrays' size mismatch, which is framed as "`probe_value(...)` threw" with that cause. Nothing can store a value of this type, since every `SArray` constructor refuses it: a producer fails its conformance check and a wire fails its type clause. I added no arm.
  - **The storage check.** `_stored_mutable` stays where it was, at the top of the position walk and in `retype`. A `SizedVector` over a `Vector` therefore stays `:mutable` at `""`.
  - **A static array of elements that are not isbits is now one opaque leaf**, by the same outermost rule that applies to any struct (D-237). This holds for `SVector{2,Matrix}`, `SVector{2,BigInt}`, `SVector{2,SizedPair}` and `SVector{2,Symbol}`. So D-506's pin "`:mutable` at `[1]` inside an SVector" flips. At a port the type is now a legal handle, stored whole by reference, and the build passes. At a root input it would be `:handle_at_root`. The three `mutable_position` pins at `[1]`/`[1,1]` retire.
  - **The allocation testsets** pass in the gate. The probe reads 0 B and an inferred type for a gather and a flatten of a struct holding an `SVector`, a normalizing struct, a validating struct and an `SMatrix` (`s02_shape.out`). I did not run the `phase_bodies` and `(Float64, LinearizeDual)` measurement separately; it is handed on.
- Also found: `SHermitianCompact` now walks as its 6 stored leaves, where the old arm laid out its 9 elements and rebuilt it through a constructor. It round-trips `===`. A `FieldVector` is named by its fields (`x`, `y`, `z`), while the selector grammar still accepts only `[k]` on it, since `resolve_leaf` is unchanged.
- Alternative rejected: keep a StaticArray arm in the walk and the builders. Under Cut A that arm still calls `P(elements...)`, which for a `FieldVector` is the author's constructor (the record's p03).
- Probes: `s02_shape.jl` and `.out`, plus the record's p03 and p04.
- Hunks that change under the alternative: in `src/leaves.jl` the removed StaticArray methods and branches, `_named_parts`, and the `SArray` arm in `declare.jl`. In the tests, the flipped `[1]` pins in `test_leaves.jl` and the `SVector{2,SizedPair}` line in `test_build.jl`.

**R2. A function type is one opaque leaf, whatever it captures.** The other reading under test.
- Seam: how the walk treats a closure.
- Reading taken: `_opaque(P)` also holds for any concrete immutable `P <: Function`.
- The owed probe: `retype(ProbeDual, closure{Float64})` gives `closure{Dual}`, which is concrete and isbits. Under Cut A alone, `new` rebuilds it, and f(10) returns Dual(20).
- Built and run, at `(Float64, ProbeDual)`, through `Constant` and through an unpinned producer, into an `Any` entry and a concrete one (`s03_closure.cutA_walked.out` against `s03_closure.opaque.out`):

| Closure | Cut A alone, walked | Opaque reading |
|---|---|---|
| Captures nothing | `IllegalPortType :no_leaves` | runs |
| Captures a String | runs | runs |
| Captures a Float64, through `Constant` (pinned) | runs | runs |
| Captures a Float64, unpinned producer | runs | `ConformanceFailure :field_type` at ProbeDual |

  The last row fails because an opaque leaf's type parameters still follow the scalar, as a handle's do. The cell is `F{Dual}` and the producer emits `F{Float64}`: a handle built from literals, refused exactly as an `OffsetField` built from literals is.
- This settles section 14's question for function types: their parameters walk, as any opaque leaf's do.
- Alternatives rejected:
  - Walked by its captures. This is what Cut A alone gives. The descriptor would still call the type opaque while the walk opens it, and a closure that captures nothing would stay refused.
  - Opaque with its parameters pinned. Literal captures would then work, but a closure that captures state at the activation would be refused, and the rule would differ from a handle's.
- Hunk that changes: `_opaque` in `src/leaves.jl`, and the closure pin in `test_leaves.jl`.

**R3. The enum arm keeps its first instance.**
- Built as the record had it. A `Gear` probe value is `up` (`s02_shape.out`).
- Alternative: an enum needs a method. Hunk: one line in `declare.jl`.

**R4. `new` does not convert.**
- `_embed`, `_drop_partials` and `build.jl:42`'s `retype_value` on `x_init` all pass exact types; the gate is green on them.
- One exception: `retype_value` converts every `Float64` leaf, pinned ones included. On a struct with pinned `Float64` fields it now throws a `TypeError` inside `new`. This surfaced only in a test oracle, which I replaced with literals. No source caller meets it, since the state vocabulary has no structs.
- Alternative: make `retype_value` read `retype`'s leaf types, as `_embed` does. Not built.

**R5. The `Char` refusal.**
- Reason `:primitive`. Its position is spelled as `:mutable`'s is, an `SArray` element by index (`"[1].c"`) and a tuple by position (`"2"`).
- `Ptr` and a user's `primitive type` take it too. `Bool`, `UInt8` and enums do not.
- One walk, `unstorable_position`, replaces `mutable_position`. `place!` picks `:mutable` when `_stored_mutable` holds of the type found, and `:primitive` otherwise. The message reads the type back from the payload, so the kind gains no field.
- Alternative: a second walk beside `mutable_position`, as section 9 sketched. It would duplicate the traversal and the index spelling.
- Hunks that change: `leaves.jl`, `build.jl` and `place!`'s two root-input checks, and the `test/imports.jl` name.

**R6. A `zero` that throws.**
- Reading taken: framed as `UserCodeFraming` with `fn = "zero"` and `inner = P`, fail-fast. The message names the method that can replace it.
- Alternative rejected: a miss with reason `:refused`. That keeps `cause` on both the miss and the diagnostic, and gives a miss two causes.
- Found: when the owner defines no `zero`, Base's fallback `zero(T) = convert(T, 0)` calls the type's constructor with `0`. The chain therefore reaches a user constructor through Base. `Above1` is the test case. N8 accepts this.

**R7. `MissingProbeValue`'s fields and message.**
- Fields: `face`, `declared`, `reason` (`:no_method` or `:wrong_type`), `inner`, `observed`. `cause` is gone.
- The message names both the method and the wrapper, and names the inner struct when it sits inside the declared type. Text in section 8.
- Alternative: keep `cause`. Nothing produces one any more.

**R8. Fixtures that flip.**
- From a value to `:no_method`: `NoDefault`, `WithDefault` (its `P()` is never consulted), `PartialDefault` (was framed), `Banded` (the name's default), `Vec3` (no overflow any more), `Pair`, `Positive` (was `:refused`), `Pose3` (a `FieldVector`), and the nested `@NamedTuple{a, p::Positive}`.
- Two flip the other way:
  - `Tuple{ZeroArgOnly,Float64}` goes from a miss to a value.
  - `FloatOnly{Float64}` goes from the lift's frame to a value at ProbeDual, built by `new`.
- Pins retired: the D-503 testset, the D-505 testset, the lift-frame testset, the `:refused` pins, the `T()` and name-default frames, and the fixtures `Clamped`, `HoldsPositive`, `Shifted`, `QuietOnly`, `TwoDefaults`, `KwDefault`, `Pegged`, `Flat3`, `Halved`, `RaisingDefault`, `HoldsPositiveBeside` and `PinnedProbed`.
- Fixtures that gained a method: `RQuat`, with §9.3's own example; `FloatBound` (a walk refusals fixture); `BoundedPair` in `test_linearize.jl`; and `FloatOnly`.

**R9. A constructor call Cut A does not reach (new seam, not built).**
- `_seed_site!` in `src/linearize.jl:610` calls `Base.setindex(cell, seed, k)`. On a `FieldVector` root input that calls the author's constructor at the `Dual`.
- Observed in step 1 (below): a normalizing `FieldVector` gives a wrong D matrix.
- Proposed reading: write leaf k through the walk (gather, replace the leaf, `reconstruct`, scatter). Refuse an index seed on a static array that is neither an `SArray` nor a `FieldArray` as `:unseedable`, since its index k need not be its leaf k (`SHermitianCompact`).
- Alternative: keep `Base.setindex`. The increment's title would then not hold at this one site.

## 2. Blocker

None. Every ruling, N1 to N9, was buildable.

## 3. The shape built

- **`src/leaves.jl`**
  - Goes: every StaticArray arm, `mutable_position` and `_mutable_position`.
  - Appears: `_rebuild_expr`, where the struct arm emits `Expr(:new, P, args...)` while a Tuple literal and `NamedTuple` `P(tuple)` stay. Also `_named_parts` and `_joined`, `_unstored_primitive`, and `unstorable_position` with `_unstorable_position`.
  - Changes: `_opaque` takes function types. The header comments are rewritten.
- **`src/build.jl`**
  - `place!` refuses `:mutable` or `:primitive` off `unstorable_position`, and the two root-input checks read the same walk.
  - The lift's try/frame is gone; `_embed`'s docstring says it calls no constructor.
  - The miss carries no `cause`.
- **`src/declare.jl`**
  - The chain now has six methods: `Number` (`zero`, with a throw framed by name), `Enum`, `SArray` (`P(ntuple(…, Val(length(P))))`), `Tuple`, `NamedTuple`, and the fallback `ProbeValueMiss(:no_method, P, nothing)`.
  - Goes: `_construct`, `_refusing`, `_states_default`, `_call_default`.
  - `ProbeValueMiss` holds `reason`, `inner`, `observed`.
- **`src/diagnostics.jl`**
  - `MissingProbeValue` has the new fields and message.
  - `IllegalPortType` gains `:primitive`, in its docstring, its reason comment and its message arm.
  - `_probe_value_frame` keeps two branches, `probe_value` and `zero`. `UserCodeFraming.inputs` loses its lift comment.
- **Tests**
  - `test_leaves.jl`: round trips through `new` for a struct with no positional constructor, one whose constructor refuses a negative (fed -1.0), one that normalizes, and a `FieldVector` with only a zero-argument constructor. Also a `Dual` rebuild, the `TypeError` on a leaf of the wrong type, `SHermitianCompact`'s 6 leaves, the primitive positions, a function type as one leaf, and the naming of an `SArray` of structs and of a `FieldVector`.
  - `test_build.jl`: four probe-value testsets plus a primitive testset.
  - `test_diagnostics.jl`: the kind roster and the renderings follow the new kinds and messages.
  - `test_linearize.jl`: one method.
  - `imports.jl`: the renamed function.

## 4. The observation of step 1

Before any change, at 9681d307 (`s01_read_effects.before.out`):
- **The stepper advances no struct.** A struct and a `FieldVector` in `x_init` are both `IllegalStateLeaf :wrapper`, by §7.1's closed vocabulary.
- **A normalizing struct port re-normalizes at every gather.** Over 200 frames, the consumer's read differed from the producer's value in 61 frames, by at most 2 ulps.
- **A validating struct port runs.** Its producer always builds the value valid.
- **Linearization's seed at `in[1]` and `in[2]` of a normalizing `FieldVector` root input gives D = [0.4096 −0.48; −0.3072 0.36; 0 0]**, where an `SVector` gives the identity.
  - The seed's own write, `Base.setindex`, projects the seed through the constructor.
  - The pass's second seed replaces component 2 and loses the first seed's projection there.
  - The read projects again.
  - A validating `FieldVector` gives the identity, since the primal never moves.
- **No validating throw can be observed.** Every write path either builds the value through its constructor or keeps the primal. The amendment's sentence that a validating constructor "threw" at a read of a value "the stepper had advanced leaf by leaf" is not borne out. What is observed is the ulp drift at every gather and the projection at the seed.

After Cut A: not rerun, handed on. By the code, the ulp drift ends because the gather calls no constructor. The seed's projection remains through `Base.setindex` (R9).

## 5. The measurements

- **Allocation:** 0 B for `reconstruct` and `flatten!` on a nested struct with static arrays, type inferred (`s02_shape.out`). The gate's allocation testsets pass.
- **First build of a fresh process, before and after:** not run, handed on. The script is `s07_measure.sh`. `base/` is a `git archive` copy of 9681d307 with the Manifest, so no stash is needed.

## 6. What the tests pin, and the mutants

The mutants were written but not run, so none is yet known red or surviving. The script is `mutants.py`; it appends to `mutants.out` and must not run beside the gate.

| Mutant | Change | Pin meant to turn red |
|---|---|---|
| M1 | the struct arm calls the constructor | the `new` round trips, and `FloatOnly`'s value at ProbeDual |
| M2 | a function type is not opaque | the function-type leaf pin |
| M3 | the walk skips the primitive check | the primitive positions, and the placement testset |
| M4 | every refusal reads `:mutable` | the placement testset's reason |
| M5 | `zero` is not framed by name | the framing testset |
| M6 | the fields' fallback is restored | the miss testset |
| M7 | names lose the `SArray` index spelling | `leaf_names` of an `SVector` of structs, and positions |
| M8 | the chain's array method widened to `StaticArray` | `Pose3` in the miss loop |
| M9 | the miss message drops the wrapper | the exact rendering |

## 7. The gate and the examples

- **Gate:** the full run, `gate1.log`, read 11622 passes and 2 errors, both in `test_build.jl`. One was the `FloatBound` fixture missing a method. The other was the `retype_value` oracle on `Tuple{ZeroArgOnly,Float64}`. Both are fixed. `build` alone then passed 548/548 under the gate flags (`run2_build.log`). No other file changed after gate1, so the total reads **11630/11630 by composition** against the baseline of 11645. The drop comes from the retired testsets. The gate has not been rerun whole.
- **`Dual` sweep:** 157 covered, 63 skipped, 119 refused, against the baseline's 158/63/118. One zero-argument fixture moved from covered to refused at nominal, presumably a struct root input with no method. The sweep's pinned count still passes. I did not identify the fixture; handed on.
- **Examples' runner:** not run, handed on. The step 6 grep found no struct root input in `examples/src`; every root input there is a `Float64`.

## 8. The docs' wordings, as text

D-5xx stands for this increment's entry, D-507 or later.

**§7.1.** This replaces the paragraph from "The vocabulary is closed because views must materialize…" to "…excluded from the vocabulary (D-094)":

"The vocabulary is closed so that `Ẋ` has `X`'s shape, below. **The store rebuilds a value from its leaves without calling its type's constructor** (D-5xx). A gather reads back a value its producer built, so `reconstruct(flatten(x)) === x` holds for every value the walk lays out, a struct whose constructor would refuse or project the stored value included. A `Tuple` and a `NamedTuple` keep their own forms. Invariant-carrying leaves are excluded from the state vocabulary all the same (D-094), since the stepper advances a state leaf by leaf and no constructor restores an invariant there."

**§4.3.** After the sentence on what the walk reaches:

"A static array is such a struct to the walk, one tuple of its elements, and an `SArray`'s leaves are its elements in index order. **A primitive type that is neither a `Real` nor an enum has no leaf kind, and placement refuses it with its position** (D-5xx). `Char` is one, and so are a `Ptr` and a user's `primitive type`. A character rides as its code point."

If R2 is ratified, the opaque-leaf paragraph gains: "**A function type is one opaque leaf, whatever it captures** (D-433, D-5xx)."

If R1 is ratified, D-506's paragraph gains: "A static array of elements that are not isbits is one opaque leaf, as any struct holding one is."

**§13.2.** The framed-set sentence becomes:

"A root input's `probe_value` method is framed too, and so is the `zero` the framework's own method calls on a number; that frame carries the face and the type under the root's path. Where a component's own code calls `probe_value`, the frame carries that component's path and no face (§9.3, D-501)."

**Appendix C, `MissingProbeValue`:**

"Error · build · collected. Face name, declared type, the type the chain stopped at, a `reason` and its evidence (D-501, D-5xx). The reason is `:no_method`, a struct no `probe_value` method values, or `:wrong_type`, with the type of the value that a `probe_value` method or a `zero` returned."

**Appendix C, `IllegalPortType`:** after `:mutable (…)`, insert "`:primitive` (with the dotted position of a primitive type that is neither a `Real` nor an enum, such as `Char`, D-5xx),".

**Appendix C, `UserCodeFraming`:** its lift sentence becomes "The frame of a root input's `probe_value` method, or of the `zero` the framework calls on a number, carries the face and the type, under the root's path."

**Appendix D, probe value:**

"The framework's methods value only what holds no invariant of its own: a number takes `zero(T)`, an enum its first value, a static array its elements' values, and a `Tuple` or a `NamedTuple` its fields' values. A struct's probe value is its owner's to state, through a method, and an author's method overrides any of them (D-501, D-5xx)."

**Messages as built:**
- `MissingProbeValue` `:no_method`: "root input `in` declares `Pair{Float64, Float64}`, and the build synthesizes no probe value for it: a struct's probe value is its owner's to state — define `probe_value(::Type{Pair{Float64, Float64}})` if the type is yours, or wrap it in a struct of your own and define the method on that (§9.3)"
- The same, nested: "…for it: it holds the struct `Pair{Float64, Float64}`, and a struct's probe value is its owner's to state — …"
- `UserCodeFraming` for `zero`: "root input `pilot`: `zero(Rational{Int64})` threw while the build synthesized a probe value; a method `probe_value(::Type{Rational{Int64}})` can state its probe value instead (§9.3, §13.2)"
- `IllegalPortType` `:primitive`: "`a/b`: port `y` declares Tuple{Float64, Char}, which holds `Char` at `2` — the leaf walk stores a primitive type as a real or an enum alone, so carry the value as one, a character as its code point `UInt32(c)` (§4.3)"

**`code_map.md`:**
- `src/leaves.jl`, first bullet: "The leaf walk includes the enum leaf and D-237's opaque leaf, a function type among them (D-433, D-5xx). `Symbol` counts among the opaque leaves by D-243. A static array is a struct to the walk. The walk covers flatten `flatten!` and `_mflatten_expr`, reconstruct `reconstruct` and `_mreconstruct_expr`, both over `_rebuild_expr`, which rebuilds a struct with `new` and calls no constructor (§7.1, D-5xx), and the activation retype. `unstorable_position` finds the first type the walk cannot store, one `_stored_mutable` holds for (D-506) or one `_unstored_primitive` holds for (D-5xx), and spells an `SArray` element by index through `_named_parts`, as `leaf_names` does." The Spec list adds D-433 and D-5xx.
- `src/build.jl`: the probe bullet loses its lift-frame sentences and says that `_embed` calls no constructor. The layout bullet's "three layout arms (D-237)" becomes "its layout arms, `:mutable` and `:primitive` read off `unstorable_position` (D-237, D-5xx)". The Spec list adds D-5xx.
- `src/declare.jl`, the probe bullet: "`probe_value`, the synthesis chain, whose methods value a number by `zero`, an enum by its first instance, and an `SArray`, a `Tuple` and a `NamedTuple` from their parts; any other type is a miss, a struct's value its owner's method. `synthesize_probe_value` frames an author's throw as `UserCodeFraming` and refuses a value of another type; the number's method frames a throw of `zero` by name. The miss is `ProbeValueMiss`, which `_passes_chain` lets through (§9.3, §13.2, D-501, D-5xx)." The Spec list drops D-503 and D-505 and adds D-5xx.
- `src/diagnostics.jl`: the `MissingProbeValue` bullet cites D-5xx in place of D-503. Add: "`IllegalPortType`'s `:primitive`, whose message names the type at the position it reads off `unstorable_position` (§4.3, D-5xx)." The Spec list changes D-503 to D-5xx.

**`amendment_draft.md`:**
- Rationale, paragraph 3. Currently: "A constructor called on a read also acted on a value the stepper had advanced leaf by leaf. A validating one threw there and a normalizing one projected." Replace with: "A constructor called on a read also acted on values nobody had built whole. Measured on 2026-12-04, a normalizing struct re-normalized at every gather, and its reader saw a value up to 2 ulps off the one its producer wrote. At linearization's seed of one component of a `FieldVector` root input, it projected the seed. No validating throw was observed, since no write path stores an invalid value. The stepper advances no struct, by §7.1's closed vocabulary."
- Position: "a static array" reads "an `SArray`" if R1 is ratified. Add: "A function type is one opaque leaf" if R2 is ratified.
- Position, bullet 4: "names the method … and a wrapper struct" holds as built.
- Position, bullet 5: "refused at placement as `IllegalPortType`" becomes "… `IllegalPortType` `:primitive`".
- Rejected, the `Char` bullet: holds as written.
- Section 3: the §13.2 and Appendix C items are now the texts above.
- The A8/N8 note on `zero`: add that Base's `zero` fallback calls the type's constructor with `0` for a number that defines no `zero`. Such a throw is framed as the owner's code.

**Sweep outside `src/` and `test/` (step 6).** No struct root input is valued today without a method in `examples/`, `docs/src`, `README.md` or `design/companions`. One related sentence: `design/companions/migration_outline.md:32` asks for "constructor discipline that admits the walked scalar" for the walk rule, which is moot under Cut A.

## 9. Handed on

All of this is listed in the notes, section 5:
1. Run the gate whole once.
2. Run the examples' runner, after one `Pkg.instantiate()` in `examples/test`.
3. Identify the `Dual` sweep fixture that moved from covered to refused.
4. Run the mutants M1–M9 with `mutants.py`.
5. Measure the first build with `s07_measure.sh`.
6. Rerun `s01_read_effects.jl` after Cut A.
7. Settle and build R9, the seed site, if it is ratified.
8. Optionally, make `retype_value` pin by `retype`'s leaf types.

The `phase_bodies` allocation measurement at `(Float64, LinearizeDual)` was not taken separately; the gate's allocation testsets pass.

Files: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_notes.md`, `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_probes/` (`s01`–`s03` `.jl` and `.out`, `gate1.log`, `run2_build.log`, `mutants.py`, `s07_measure.sh`, `s08_docs_wordings.txt`, `base/`).
