## Delta check of the condition-entry review fixes (da4bd812 to bdcdfc1a)

**Verdict.** The delta does what section 22's rulings say, and I found no change that traces to no finding. All seven mutants that survived the first review now go red, and so do my two mutants of C2's new arms. C2 behaves as ruled on both paths, and it changes no step for any value I probed earlier: my 284 `p3_steps` cases are byte-identical, and only the two `Union` kinds flip in `p1`. I have one new item, a nit (D1). The record's abstract-`Dual` limit is accurate, and its stake is the same silent drop D-509 names, which I reproduced. Nothing is handed on. The worktree is clean at bdcdfc1a.

### New findings

**D1, nit (a companion overstates by one clause).** `design/companions/linearization_walkthrough.md:352-354` says trim's seeds enter and "the plan writes them as authored because they are already at `T`". That holds for a leaf whose cell type is `T`. A decision placed in a struct root input takes step 3 instead: `convert` at the cell's type, as the new `test_trim.jl` pin and my `p3` and `p10` cases show. The smallest fix is "writes a decision as authored where its leaf is at `T`, and converts it at the cell's type otherwise".

### Things in the delta that trace to no finding

None in the code. The only extras are bookkeeping: `pending.md`'s bullet, the record's section 22, and `review/prompt.md` and `review/report_1.md`. `trim.jl`'s "Design:" line gaining §14.3 and D-509 goes with F8.

### Prior findings

- **F1:** closed. The new testset at `test_conditions.jl` around :988 pins a partial-dropping `convert` as `:unconvertible` with `activation === D8`. §14.3 at `spec.md:13761` and D-509's Rationale now give the real reason for the order.
- **F2:** closed. `LyingPair` pins the assertion at resolution and on a later value in the specialized `apply!`.
- **F3:** closed. A `NamedTuple` with a `Symbol` field is pinned as framed, with cause `MethodError(convert, (Float64, :x))`.
- **F4:** closed. `InterruptedPair` pins an `InterruptException` arriving raw on both paths.
- **F5:** closed as ruled. The wording is kept, and the comment at `src/diagnostics.jl:1318-1320` states the limit accurately; it matches my `p6b` probe.
- **F6 / C2:** closed. See the C2 section below.
- **F7:** closed apart from D1. Section 4.3 quotes `@inline (::Authored{P,nothing})(tree) where {P} = walk_steps(tree, Val(P))`, which is verbatim `src/conditions.jl:823`.
- **F8:** closed. `spec.md:14930-14933` and `trim!`'s docstring at `src/trim.jl:570-573` say the conversion's frame propagates as it is, names no evaluation and leaves the simulation as it was. That matches what `p8_trim` showed: lifecycle `built→built` and `initialized→initialized`, checkpoint unchanged.
- **F9:** closed. The three test names now cite D-509: the section header at :757, the testset at :859, and `test_linearize.jl:498`. The comments at `src/conditions.jl:636` and `src/linearize.jl:360` add D-509 beside D-507.
- **F10:** closed. The comment now reads "§14.3's table of steps". The three spec sentences are fixed: `:unconvertible` is now "no conversion to its leaf's type", the dynamic plan holds values "as authored or converted", and Appendix C's row reads "Error · build, or a service where a condition's entry converts · fail-fast".
- **Bits-leaf arm (G2c):** closed. `D8Pair`, a non-parametric bits `FieldVector{2,D8}`, pins it.
- **G2a and R7:** accepted survivors, as ruled.

### Mutants on bdcdfc1a

Each mutant was applied alone, the routed `readers conditions trim linearize` run under the gate's flags, and the change reverted, with `git diff --stat` empty after each. Logs are in `condition_entry_review_probes/mutants/logs/`, outcomes in `logs/summary.txt`.

| Mutant | What it breaks | Red at (`test_conditions.jl`) |
|---|---|---|
| G1a | the `::L` assertion at resolution | :1047-1053 (`LyingPair`) |
| G1b | the `::L` assertion in `Authored`'s call | :1062-1063 (`LyingPair`, later `apply!`) |
| G2c | the bits-leaf arm of `_carries` | :971-977 (`D8Pair`) |
| G3a | the pinned check moved after the conversion | :991-996 (`LossyPair`) |
| R1 | the "entry's own arguments" check | :1068-1074 (`NamedTuple` with a `Symbol` field) |
| R2 | pass-through at resolution | :1081-1083 |
| R3 | pass-through on the hot path | :1089 |
| C2a | the new `Union` arm returns `false` | :971-977 (the `Union{Nothing,D8}` vector) |
| C2b | the new `UnionAll` arm returns `false` | :971-977 (the `ForwardDiff.Dual[...]` vector) |

### C2, by my own probe (`p10_c2.jl` / `.log`)

- **`_carries` still never throws.** Hostile parameters return without error: `Vector{Union{}}`, a `Union` of `UnionAll`s, `Vector{Type{Dual}}`, `NTuple{3,Union{Nothing,D8}}`, `RefValue{Union{Missing,D8}}` and `Vector{Vector}`.
  - One nit: `Vector{Type{ForwardDiff.Dual}}` reads as carrying a `Dual`. That is within C2's ruling ("a parameter that is itself a `Dual` type") and harmless.
- **A full `Vector{Union{Nothing,D8}}`** takes step 3 at the root input and the state on both paths, partials intact (`Dual(2.0,1,0,…)`, `Dual(0.5,0,1,…)`). It is refused `:unconvertible` with the activation for `m` and `s`.
- **A `nothing` element** is framed on both paths: an `ErrorException` from StaticArrays at the root input, a `MethodError` at the state. It is refused on the types for `m` and `s`.
- **No earlier step changes:** the `p3_steps` rerun is byte-identical to da4bd812, 284 of 284 agreeing. The `p1` rerun differs only in the two `Union` kinds.

### The abstract-`Dual` limit

**The record is accurate.** `_carries(Vector{ForwardDiff.Dual}, D8)` is false, so the pinned refusal does not fire.
- Without a lossy `convert`, such a vector bound for `m` or `s` takes step 3 and is framed, with clause B. It does not get `:unconvertible`.
- With a `convert(::Type{LossyV}, ::AbstractVector{<:Dual})` that keeps only the values, the decision lands silently as `LossyV(2.0, 0.5)` in a frozen field. That is the very stake the preceding Rationale sentence names.
- The concrete `Vector{D8}` and the `Union` vector are refused correctly.

**Beyond what the record names:**
- **More of the same class.** `Vector{Real}`, `Some{Dual}`, and a non-bits struct with an abstract field also fail to name the activation's `Dual`. They fit the Rationale's "a container that does not name the activation's `Dual`" but are not listed.
- **A pinned root input.** The same miss there gives a frame instead of the pinned hint, a diagnostic downgrade only.

**Why I would not change the code.** The obvious fix would refuse any `Dual` bound for a type that holds none. That would also turn a foreign-tag `Dual` into `m` or `s` into `:unconvertible`, which the suite's foreign-tag testset pins as framed. Leaving it, with the limit recorded, is a defensible choice.

### Not re-run

The gate, as instructed.

### Files

All under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`:
- `condition_entry_review_probes/p10_c2.jl` and `.log`
- `condition_entry_review_probes/p3_steps.bdcdfc1a.log` and `p1_carries.bdcdfc1a.log`
- `condition_entry_review_probes/mutants/logs/summary.txt` (the da4bd812 summary is kept as `summary.da4bd812.txt`)
- Notes: `condition_entry_review_notes.md`
