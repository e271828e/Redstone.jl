## 1. State

Everything is done. No ruling conflicted with the code, and nothing is handed on. Under C2 there is one open question, raised in §6 item 1: a parameter that is the abstract `ForwardDiff.Dual` is not refused on the types when the value is bound for a frozen field. I did not stage, commit or stash anything. The patch is the uncommitted `git diff` in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_fix`. Every line number below is in that worktree.

## 2. Item by item

All new fixtures sit at top level in `test/test_conditions.jl`, above `conditions_entry()`:
- `LossyPair` at :860
- `LyingPair{T}` at :870
- `InterruptedPair{T}` at :879
- `D8Pair` at :890

None of them is an `AbstractComponent`, so the `Dual` sweep is unchanged.

Each mutant was applied alone and run on `readers conditions trim linearize` under the gate's flags, then reverted. `git diff --stat` matched the pre-mutant stat every time. The script is `condition_entry_fix_probes/mutants/run_mutants.py`, the logs and `summary.txt` are in `mutants/logs/`, and all 9 mutants went red.

1. **F1.** Testset :991, "the pinned refusal runs on the types before a conversion that would drop the partials (§14.3, D-509)". `LossyPair`'s `convert` from `SVector{2,<:Dual}` keeps only the values. An `SVector` of two seeded `D8`s into `m` and into `s` gives `ConditionResolution` `:unconvertible` with `declared === LossyPair` and `activation === D8`, on both paths through `both_failures`.
   - Mutant **G3a** moves the refusal into the catch. It went red at :991: resolution landed the value with no throw, and `diagnostics(nothing)` threw.
2. **F2.** Testset :1047, "a conversion that returns another type is framed, its cause the result's assertion (§14.3, §13.2, D-509)". `LyingPair`'s `convert` returns an `SVector` when `a < 0`.
   - At resolution, at `D8` on `u`, `m` and `s`, both ways: `UserCodeFraming` with `inner === LyingPair{Float64}` and a `TypeError` cause.
   - On a later value in the specialized `apply!`, at `D8` for `u` and at `Float64` for `u`, `m` and `s`: framed with a `TypeError` cause.
   - **G1a** went red at :1052 and :1047. The value landed silently, so `err === nothing`.
   - **G1b** went red at :1062 and :1063. The hot path threw raw: `MethodError(Float64, (Dual…,…))` at `D8` and `MethodError(convert, (Float64, (-1.0, 0.0)))` at `Float64`.
3. **F3.** Testset :1068, "only a missing `convert` on the entry's own arguments is `:unconvertible`, one met inside a conversion is framed (§14.3, D-509)". The value `(a = :x, b = 1.0)` goes into `(a = 0.0, b = 0.0)` on `u`, `m` and `s` at `D8`. It is framed with `inner === @NamedTuple{a::Float64, b::Float64}`, and its cause is `MethodError` with `f === convert` and `args === (Float64, :x)`.
   - **R1** went red at :1073, where the result became a collected `ConditionResolution(:unconvertible)`, and at :1068.
4. **F4.** Testset :1080, "an interrupt inside a conversion passes the frame raw, at resolution and in the specialized `apply!` (§14.3, §13.2)". `InterruptedPair`'s constructor throws `InterruptException()` when `a < 0`.
   - At resolution on `u`, `m` and `s`, both ways, the exception arrives raw.
   - From a later specialized `apply!`, at `D8` for `u` and at `Float64` for `u`, `m` and `s`, it also arrives raw.
   - **R2** went red 6 times at :1083 and **R3** 4 times at :1089. In each case the exception arrived wrapped as `DiagnosticError{UserCodeFraming}` with an `InterruptException` cause.
5. **The bits-leaf arm.** It is covered in testset :971, "a `Dual` its type declares through a `Union`, an abstract parameter or a bits field converts at the cell's type (§14.3, D-509)".
   - `D8Pair <: FieldVector{2,D8}` has no type parameters. Into the `StrictPair` root input and the state, it lands `===` `StrictPair{D8}(seed, D8(0.5))` and `SVector(seed, D8(0.5))` on both ways.
   - Into `m` and `s` it is `:unconvertible` with `activation === D8`.
   - **G2c** went red at :971: step 2 ran, and the frame's cause was StaticArrays' "constructor for StrictPair{Float64}(::Dual, ::Dual) is missing".
6. **C2.** Code at `src/conditions.jl:571-585`, quoted verbatim in §3. The pins are in testset :971:
   - `Union{Nothing,D8}[seed, D8(0.5)]` lands `===` with its partials on `u` and `x`, and is `:unconvertible` with `activation === D8` on `m` and `s`. Mutant **C2u** makes the `Union` method return `false`. It went red at :971 with the same missing-constructor frame.
   - `ForwardDiff.Dual[seed, D8(0.5)]` lands `===` on `u` and `x`. Its `m` and `s` cases are deliberately not pinned (see §6 item 1). Mutant **C2a** makes the `UnionAll` method return `false`. It went red at :971 the same way.
   - The comment above `_carries` is updated.
7. **F5.** I added the limit to the comment above `_conversion_frame` at `src/diagnostics.jl:1318-1320`. No behaviour changed.
8. **F8.** I added to `trim!`'s docstring at `src/trim.jl:570-573`: "A conversion that a condition's entry runs is not model code either. Where it refuses a later iterate's value, its `UserCodeFraming` propagates as it is. It names no evaluation and leaves the model as it was."
   - I wrote "model", not "simulation": the docstring talks about the model throughout, and its sibling sentence says "It leaves the model as it was".
   - I wrote `UserCodeFraming`, not "frame", because "frame" is a glossary term (`g-frame`, the time frame). Rule 26 says to unwind it into plain words.
   - Under rule 33 the `# Design:` line at :475 gains §14.3 and D-509.
9. **F9.**
   - The section header at `test/test_conditions.jl:757` now cites `(§14.3, D-509, D-238, D-507)`, with the dashes trimmed so the width stays 82 characters.
   - Testset :896 now cites `(§14.3, D-509, D-238, D-507)`.
   - `test/test_linearize.jl:498` now cites `(§14.10, §14.3, D-509, D-507)`.
   - The comment at `src/conditions.jl:636` reads `(§13.2, D-507, D-509)`, and the one at `src/linearize.jl:360` reads `(§7.1, §14.10, D-507, D-509)`.
10. **F10.** At `src/conditions.jl:719`, "§14.3's converter table" became "§14.3's table of steps".

## 3. C2

```julia
# Whether a type says it holds an `S`: itself, a parameter at any depth, where a
# `Vector`'s element type sits, or a leaf of a bits type. A `Union` parameter is
# read through its members, and a `UnionAll` one, such as the abstract
# `ForwardDiff.Dual`, holds where it is an `S` type; a parameter that is no type,
# such as a width, holds none (D-509). `leaf_types` alone throws on a type whose
# fields are abstract and hides a `Vector`'s elements, so it runs only where a
# bits type's finite fields make it safe.
_carries(::Type{V}, ::Type{S}) where {V,S} =
    V <: S || any(p -> _parameter_carries(p, S), V.parameters) ||
    isbitstype(V) && any(L -> L <: S, leaf_types(V))
_parameter_carries(p::DataType, ::Type{S}) where {S} = _carries(p, S)
_parameter_carries(p::Union, ::Type{S}) where {S} =
    any(member -> _parameter_carries(member, S), Base.uniontypes(p))
_parameter_carries(p::UnionAll, ::Type{S}) where {S} = p <: S
_parameter_carries(_, ::Type) = false
```

- **It throws on nothing.** The probe is `condition_entry_fix_probes/p_c2.jl`, with its log `p_c2.log`. It runs the reviewer's 35 `p1_carries` kinds plus 23 more, 58 in all, and reports "cases: 58, throws: 0". The additions include:
  - `Vector{Union{}}`, `Val{Union{}}` and `Val{Tuple{Vararg{Int}}}`
  - `Vector{Union{Missing,Nothing,Dual}}`, `Vector{Union{Nothing,SVector{2,Dual}}}` and `Vector{Union{Nothing,ForeignDual}}`
  - `Vector{ForwardDiff.Dual}`, `Vector{Dual{Nothing}}` and `Vector{Dual{Nothing,Float64}}`
  - `Vector{Real}`, `Vector{Vector}` and a UnionAll element type
  - `Ph{ForwardDiff.Dual}` and `Ph{Union{Int,Dual}}`
  - a `TypeVar`, `Union{}`, a `Task`, an enum, and the `D8`-field bits struct

  Readings of `(carries any Dual, carries D8)`: `Vector{Union{Nothing,Dual}}` gives (true, true), `Vector{Union{Int,Nothing}}` (false, false), `Vector{ForwardDiff.Dual}` (true, false), `Vector{Union{Nothing,ForeignDual}}` (true, false), and `Vector{Real}` (false, false).
- **A `nothing` element.** `Union{Nothing,D8}[seed, nothing]` at `D8` takes step 3 and agrees on both paths:
  - On `u` it is framed. The cause is StaticArrays' "The constructor for StrictPair{Dual…}(::Dual, ::Nothing) is missing!", an `ErrorException`, so the message has no clause.
  - On `x` it is framed with `MethodError: no method matching Float64(::Nothing)`.
  - On `m` and `s` it is `:unconvertible` with `activation === D8`, refused on the types.
  - `[nothing, nothing]` gives the same results.
  - At `Float64`, `Union{Nothing,Float64}[1.0, nothing]` is framed on all four homes, and `[1.0, 0.5]` lands.

## 4. The gate

- **Command:** `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl`
- **Result:** green, rc=0, `Redstone | 12023  12023  11m16.7s`. That is +76 against 11947, with `conditions` at 485 and `build` at 594.
- **Log:** `/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_fix_probes/gate.log`
- The routed run before the mutants read `selected | 2525 2525`, in `condition_entry_fix_probes/routed_1.log`.

## 5. Patch

`6 files changed, 141 insertions(+), 13 deletions(-)`

## 6. Other things I saw and left alone

1. **The abstract-`Dual` parameter and the pinned refusal.**
   - **What happens.** `_carries(Vector{ForwardDiff.Dual}, D8)` is false, because the `UnionAll` arm asks `p <: S` and `ForwardDiff.Dual <: D8` is false. So `ForwardDiff.Dual[seed, D8(0.5)]` bound for `m` or `s` at `D8` is not refused on the types. It takes step 3 and is framed: "constructor for StrictPair{Float64}(::Dual, ::Dual) is missing", with no clause.
   - **The risk.** A `convert` that accepts `AbstractVector{<:Dual}` and drops the partials would land such a value in a frozen field as a constant, which is F1's case.
   - **Why I built it this way.** I read "a parameter that is itself a `Dual` type" relative to the `S` asked about. That keeps the pinned test "decided on the types", the way the concrete foreign-tag `Dual` is already handled.
   - **The alternative.** If the coordinator wants that value refused, the arm becomes `p <: ForwardDiff.Dual && typeintersect(p, S) !== Union{}`.
   - **What is pinned.** I pinned only `u` and `x` for this value, so either choice keeps the pins green.
2. **Two new names.** `_parameter_carries` is a new private helper. `code_map.md:268` names only `_carries`, and it still reads true.
3. **How the new pins fail.** Like the existing pins in the section, several fail as "Error During Test … Got exception outside of a @test", because `both_ways` or `diagnostic(err)` throws outside a `@test`. The testset aborts at its first failing value. That is still red, but the later cases in the same testset do not report.
4. **The harness.** Several background-task completion notices arrived before their processes had ended. I confirmed each run's end from its own log line before reading any result.
