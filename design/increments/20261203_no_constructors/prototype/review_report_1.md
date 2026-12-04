# Cold review of 6d9f7c47: the framework calls no constructor of a type it does not own

I found one code regression (F1), one stale docstring on an exported name (F2), and a few lower findings and questions. The gate, the examples and every mutant of section 18 are green. I made no commit, stash or branch. Both worktrees have an empty `git diff`, and no probe sits inside a worktree.

- Notes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_notes.md`
- Probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review_probes/` (each `.jl` has its `.out` beside it, and a `.parent.out` where I ran it on `2ed877b0`)

## 1. Findings

**F1. A function type at a port beside a walked `Float64` breaks every build at a non-nominal activation. Defect of the code and a missing test. It is a regression.**
- **What:** `_opaque` now treats an isbits function type as one leaf. `_leaf_values` still opens any isbits value, a closure or a callable struct included.
  - `_embed` pairs `leaf_types(P)` with `_leaf_values(v)`, so at `ProbeDual` or `LinearizeDual` the captured `Float64` goes where the function belongs.
  - It goes wrong only when the port's type differs between activations, for example a tuple, NamedTuple or struct holding a callable beside a `Float64` that walks.
  - `_drop_partials` (`src/model.jl:208`) and `retype_value` read `_leaf_values` the same way.
- **Where:** `src/leaves.jl:339`, the generic `_leaf_values(value) = isbits(value) ? …`, read by `_embed` at `src/build.jl:156-159`.
- **Probe:** `r01_function_in_container.jl`, with `struct Gain <: Function; k::Float64; end`.
  - At the commit, `Tuple{Gain,Float64}` from a source into a consumer raises `InternalInvariant: probe input b/p: Tuple{Float64, Dual…} at an entry declaring Tuple{Gain, Dual…}` at both Dual activations and under `linearize(sim)`.
  - `Holder{Gain,Float64}` raises a raw `TypeError: in new, expected Gain, got a value of type Float64` out of `build`.
  - At the parent all of these build and linearize (A = [-1.0]).
- **Measured against:** D-507's "A function type is one opaque leaf, whatever it captures", and §4.3.
- **Smallest fix:** `_leaf_values(value) = isbits(value) && !_opaque(typeof(value)) ? Iterators.flatten(…) : (value,)`.
  - I applied it, ran r01, and restored the file. Everything builds at three activations and linearizes (`r01_function_in_container.fixed.out`).
  - Test to add: such a tuple or struct port built at `(Float64, ProbeDual)`, plus `collect(_leaf_values(closure)) == [closure]` in `test_leaves.jl`.

**F2. The `linearize` docstring still states D-428's superseded refusal. Defect of the docs (exported name, on the API page).**
- **Where:** `src/linearize.jl:255-256`: "A root input whose value does not convert to the seeded scalar is refused as `ConditionResolution`."
- **Measured against:** D-507 and §14.10: "The lift calls no constructor of the root input's type and refuses nothing".
- **Probe:** `r09_lift_operating_point.jl`.
  - Plain parametric struct, FieldVector, `SArray` of structs, a tuple holding a struct, a pinned one, and a discrete consumer beside a continuous one: all linearize with the right ẋ₀, A = -2, and zero constructor calls at the Dual.
  - At the parent, three of them are `:unconvertible [checkpoint]`.
- **Fix:** delete the sentence. The `about` paragraph already covers that form's `ConditionResolution`.

**F3. An `SArray` of non-isbits elements is now one opaque leaf, yet an index step enters it and the descriptor marks it `vector`. Defect of the code or the docs (low); a question for the user.**
- **Where:** `src/readers.jl:517` (index arm) and `src/descriptor.jl:317`.
- **Probe:** `r02_opaque_sarray_steps.jl`.
  - Commit: an `SVector{2,Symbol}` port has `leaf_types == [SVector{2,Symbol}]`, yet `h[1] -> :a` and the marker is `vector`/`symbol`.
  - `Tuple{Symbol,Symbol}`, also opaque, gives `h[1] -> :not_indexable` and marker `opaque`.
  - Parent: `SVector{2,Symbol}` had two Symbol leaves. `SVector{2,Matrix}`, legal since R1, behaves the same way.
- **Measured against:** §14.4, "A step never enters an opaque leaf", and §13.9's `struct` row as "a value the leaf walk opens". §13.9's table lists the `SArray` row first, so the docs can be read either way.
- **Smallest fix:** add `!_opaque(in_hand)` to the index arm (refuse as `:opaque_leaf`) and `!_opaque(face_type)` to the vector row. Or the spec names the exception.

**F4. `probe_value` is in neither Appendix A, Appendix B nor `docs/src/api.md`, so it has no governed docstring. Docs gap; a question for the user.**
- D-507 makes it the one method an author must write for every struct root input. The gap existed before, but this commit makes it matter.
- **Where:** spec lines 15399-16234 mention it nowhere, and `src/declare.jl:1023-1036` has no docstring.
- **Fix:** a recall line in Appendix A, an entry in Appendix B and the API page, and a docstring per `docstring_rules.md`.

**F5. A closure built from literals at an unpinned port tells the author to remove a `Pinned` it does not have. Defect of a message (low).**
- **Where:** `src/diagnostics.jl:1171` → `src/leaves.jl:377-379`.
- **Probe:** `r07_function_type.jl`. A closure capturing a `Float64` gives `ConformanceFailure: y_state returns f::var"#43#44"{Float64}, declared …{Dual…} — if this leaf participates in differentiation, remove its Pinned`.
- **Measured against:** D-507's sentence that such a closure "is refused as a handle built from literals is". The hint is older and gave the same wrong advice for handles. R2 now routes isbits closures to it.
- **Fix:** where the declared type is opaque and the entry walks, the hint names `Pinned` as the cure.

**F6. A hand-built enum with no instance is framed as an author's `probe_value(::Type{E})` that threw. Defect of a message (very low).**
- **Where:** `src/declare.jl:1031`. No author method exists; the framework's own `first(())` threw (`r03_chain.out`).
- **Measured against:** §9.3, "A `probe_value` method that throws … is user code".
- An `@enum` always has at least one instance, so this needs a hand-built primitive type. It could be accepted as is.

**F7. A singleton type at depth is now a miss with wrapper advice. Question for the user (low).**
- **Where:** `src/declare.jl:1036`.
- **Probe:** `r03_chain.out`. A `Tuple{Float64,Nothing}` root input gives `:no_method` on `Nothing`: "define `probe_value(::Type{Nothing})` if the type is yours, or wrap it…". The parent valued it.
- **Consistent with N1.** A singleton has one value and no invariant, and `P.instance` would value it with no constructor call.

**F8. Code map nit (docs).** `design/code_map.md:859-860`, the `src/leaves.jl` entry, reads "A static array's walk as any struct's do (D-507)". It lacks a noun: "A static array's parameters walk as any struct's do".

**F9. Message nit.** The `:primitive` message at position `""` reads "declares Char, which holds `Char` — …" (`src/diagnostics.jl:975`, `r05_primitive.out`). It is true but redundant at the top level.

## 2. Survivors

M1 to M16 of section 18 are all red. Of my ten additions (`rv_mutants.py`), seven are red. Three survived both the routed subset and the full suite (`rv_mutants.out`, `rv_mutants_full.out`):

- **M17: `_vector_tap_remedy` tests `StaticArray` instead of `SArray`** (`src/diagnostics.jl:2287`). Under it, a whole FieldVector `u` or `y` tap would be told to "write one tap per component, each with an index step", which a FieldVector refuses (`r08_static_arrays.out` shows the correct text). This is a missing test: a rendering assertion on `TapResolution :vector_tap` for a FieldVector.
- **M20: the `:wrong_type` source tests `Real` instead of `Number`** (`src/diagnostics.jl:854`). A `Complex`-like number whose `zero` returns another type would be told only "a `probe_value` method returned it". This is a wording branch outside the asserted fragments, acceptable under section 21. One `Complex` rendering assertion would kill it.
- **M21: a mutable callable `<: Function` made an opaque leaf instead of refused `:mutable`** (`src/leaves.jl:23`). This is a missing test: `unstorable_position` or placement on a `mutable struct … <: Function` should give `("", T)` and `:mutable` (D-237).

## 3. Totals

- **Gate:** Julia 1.13.3 (the floor), gate flags, review worktree at `6d9f7c47`. 11661 of 11661 pass, 16 min 25 s (`gate.out`).
- **Dual sweep:** 158 covered, 63 skipped, 118 refused.
- **Examples:** 344 of 344 (`examples.out`).
- **First build of a fresh process:** `Longitudinal` at `(Float64, ProbeDual)` through `examples/test`, `--startup-file=no`, six alternating runs (`r10_firstbuild.out`). The commit averages 1.074 s and the parent 1.067 s, +7 ms (+0.6%), inside the run spread of 1.056 to 1.095 s.

## 4. What I checked and found sound, by item of section 21

- **Gate:** green, as above.
- **Sweep:** no constructor call outside section 20 and C1.
  - `trace.jl:246/258` and `dataplane.jl:391-392` convert to the same type, which is the identity. A tampered trace becomes `CheckpointMismatch`.
  - `dataplane.jl:478` (`stage!`) and `conditions.jl:481/522/545/766/806` are section 20 and C1.
  - `declare.jl:1033/1035` are the ruled `SArray` and NamedTuple methods. `library.jl:902` is library code. `readers.jl:859` is the framework's own type. `linearize.jl:606` meets an `SArray` alone. `zero` follows R6.
- **Rebuild** (`r04_rebuild.out`): all ten structs read back as written, allocate 0 B, have inferred types, and build at three activations. The ten were an inner constructor with fewer arguments than fields, `Nothing` and `Missing` fields, a `Union` field (opaque), a field of a struct with no fields, `Tuple` and `NamedTuple` fields, an `SMatrix`, an `SArray` of refusing structs, an `SDiagonal`, a `FieldMatrix` and a nested parametric struct.
- **Chain** (`r03_chain.out`):
  - `Complex`, `Rational`, `SVector{Complex}`, a two-field `Number`, `Bool` and `Complex{Bool}` are valued.
  - A number with no `zero` is framed `"zero"` at the root and at depth.
  - A `zero`, or a method on an element, that returns another type is `:wrong_type` at the root and at depth.
  - A method that throws inside a NamedTuple is framed `probe_value`.
  - An empty `Tuple`, empty `NamedTuple` and `SVector{0}` are `:no_leaves` before the chain. `Tuple{Float64,Tuple{}}` is valued.
  - Exceptions are F6 and F7.
- **Primitive refusal** (`r05_primitive.out`):
  - `Char`, a user's 24-bit `primitive type` and `Ptr` are refused `:primitive` at a port, a pinned port and a root input, with the right positions: `c`, `2`, `p`, `[1]`, `[1].c`, `2.2`.
  - `Bool`, `UInt8`, an enum and a tuple of them pass. A `Char` behind an opaque leaf, or in an `s` store, is untouched.
- **Function type** (`r07_function_type.out`): closures capturing a `Float64`, a `String` or nothing, a callable `<: Function`, and `sin` are opaque with an `opaque` marker. They build at three activations when pinned, run and linearize, and are `:handle_at_root` at a root input. A callable that is not a `Function` is walked as a struct with a `struct` marker. Exceptions are F1 (inside a container) and F5.
- **Static arrays** (`r08_static_arrays.out`):
  - A `SizedVector` over an `SVector` is walked, with names `data[1]` that resolve.
  - A `SizedVector` over an `MVector` and a `SizedMatrix` over a `Matrix` are `:scalar_bound` unpinned and build pinned as opaque.
  - A struct holding an `MVector` is opaque.
  - A FieldVector has names `a`, `b`, `c` that resolve, a `struct` marker, a `y` tap `k.b` that linearizes, a `u` tap `in.a` refused `:unseedable`, and a whole tap refused `:vector_tap` with the right text.
  - In an `SVector` or `SMatrix` of structs, every printed name, such as `[1].x` or `[1,1].x`, resolves and reads its leaf. The walk-clause diagnostic names `a` and `[1].x`.
  - Exception: F3.
- **Lift at the operating point** (`r09`): sound. F2 is the docstring only.
- **Messages:** `MissingProbeValue`'s two branches, the `zero` frame (with a face and with a component path) and `:primitive` match §9.3's example and Appendix C at each raiser. Nits are F9 and M20.
- **Docs against the code:**
  - §9.3, §13.2 and Appendix C never call the lift a constructor (F6 of the probe value's delta check holds).
  - No file outside the log, increments and reports cites D-428, D-503 or D-505 as standing. `pending.md:73` cites them with "supersedes".
  - The code map's entries match the code apart from F8.
  - Exported docstrings the commit touches: `linearize` is stale (F2). `Pinned` and `descriptor` are unchanged and sound.
- **Mutants:** 23 of 26 red. The three survivors are above.
- **First build:** measured, no regression.

## 5. What I hand on

Neither of these is caused by this commit; both exist at the parent.

- **`r06_ptr_frozen.out`:** an unpinned `Ptr{Float64}` producer wired into a `Pinned` entry raises an `InternalInvariant` from `_walking_leaf` (`src/build.jl:979`). The type has no leaves, and the wire pass runs ahead of placement's `:primitive` refusal. The parent behaves identically.
- **Tuple positions are not selectors:** a diagnostic spells a tuple slot `"2"` or `"2.2"` (the walk clause's "at leaf `1`", and the new `:primitive` position), but `h.1` is `:leaf_syntax` and a tuple takes no index step. Section 21's rule that every printed leaf name resolves as a selector holds for static arrays, not for tuples.
