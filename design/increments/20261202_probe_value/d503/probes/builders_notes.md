# Notes: probe_value_x1 (D-503 and the lift frame's two wordings)

Worktree `../probe_value_x1`, detached at `5c7ae1ef`. Nothing committed.

## M1, the reading (2026-12-03)

Read: AGENTS.md, code_rules.md whole, code_map entries for build, declare,
diagnostics; D-501, D-503; spec §9.3 (5810-5919), §13.2 (11712-11730),
Appendix C's UserCodeFraming (16468); the previous notes §2, 3, 5, 9-12; the
code sites.

Baseline probe `p01_baseline.jl` / `.out` on the pristine tree:
- `hasmethod(RQ{Float64}, ())` false, `hasmethod(RQ, ())` true, the chain
  gives `RQ{Float64}(NaN, NaN, NaN, NaN)`.
- `@kwdef` parametric: `hasmethod(KwQ{Float64}, ())` true.
- `NamedTuple()` exists and is `(;)`; `Tuple` has none.
- Among Base/stdlib/StaticArrays/ForwardDiff parametric names, only
  `NamedTuple`, `SVector`, `SArray`, `MVector` and `Dual` have a zero-arg
  method; the static arrays and `Dual` never reach the fallback arm (their own
  arms), so `NamedTuple` is the one Base name the new branch meets.
- The lift frame's remedies both work: `Pinned{FloatOnly{Float64}}` builds at
  `ProbeDual` with the input kept at `FloatOnly{Float64}`; a type whose
  constructor takes any scalar lifts.
- The lift frame for a part's constructor names the whole tuple type (A6).

## M2, the build (2026-12-03)

Source: declare.jl's fallback arm calls `_call_default(P, P)` where
`hasmethod(P, ())`, else `_call_default(P.name.wrapper, P)` where the name has
one and is not `P`, keeping a value `isa P`; else the fields. `_call_default`
frames a throw at `P` with `called` set to the name where it is not `P`.
`UserCodeFraming` gains `called`; `cell_layout` and `at_component` copy it.
`_probe_value_frame`: the name's frame spells `RQuat()` and the remedy at
`RQuat{Float64}`; the lift's frame says "rebuilding `X` from the probe value
... at the activation's scalar threw" and names the two remedies.

Probe `p02_built` on the patched tree: RQ takes the name's default (no NaN) at
both scalars; own `P()` wins; other parameterization falls to the fields (both
outcomes); the name's throw framed with face; the lift's new wording; NT ok.

Seam 3 finding (`p03_vararg`, `p04_overflow`): on Julia 1.13.3 a
`StackOverflowError` is not caught by `try`/`catch` (a two-line pure-Julia
check confirms). The idiom `Vec3(xs::Real...) = Vec3(promote(xs...)...)`
recurses at zero arguments. Before D-503 `Vec3{Float64}` built from its fields;
now the build dies with a raw `StackOverflowError`, once with SIGILL (signal 4).
The same pre-existed for a non-parametric `Flat3` through the own branch (R5).
A vararg that throws (`Vec3c`, `Vec3d`) is framed; a keyword-only `KwOnly()`
returns a value and is used. Reading kept: `hasmethod`, as R5.

Tests: test_build.jl fixtures `RQuat`, `Attitude` (swept), `TwoDefaults`,
`KwDefault`, `Banded`, `Pegged`, `Splatted`, `HoldsPositiveBeside`,
`CallsFamily` (swept, refused at nominal), `PinnedProbed`; one new testset and
lines in four. test_diagnostics.jl: kinds list + rendering.
code_map: declare.jl bullet + D-503; diagnostics.jl bullet + §9.3, D-501, D-503.
Battery run from design/: all OK.

## M3, runs and mutants (2026-12-03)

- Baseline routed (`baseline_tree/`, a `git archive` of 5c7ae1ef, gate
  flags): 3495 pass, exit 0; build 528, diagnostics 1164; sweep 155 covered,
  63 skipped, 118 refused (`baseline_routed.log`).
- Patched routed: 3523 pass, exit 0; build 552 (+24), diagnostics 1168 (+4);
  sweep 156 / 63 / 119: `Attitude` covered, `CallsFamily` refused
  (`routed1.log`).
- Mutants `p05_mutants.jl` + `p05_list.jl`, each running `test_build` and
  `test_diagnostics` whole: control green, X01 to X12 red
  (`p05_mutants_results.txt`).
- Gate and examples launched in background (`gate.log`, `examples.log`).
- Gate (code_rules.md command): 11599 of 11599, exit 0, 13m46s; sweep
  156 / 63 / 119 (`gate.log`). Examples: 337 of 337, exit 0 (`examples.log`).
- Done; report handed back. Nothing committed.

## M4, the user's rulings on the seams (2026-12-03)

- Seam 3 reversed: `_states_default(callee) = hasmethod(callee, ()) &&
  !which(callee, ()).isva` gates both branches. `p06_which` confirms: the
  promoting vararg reaches an `isva` method; `@kwdef`, keyword-only, optional
  argument, a partial `@kwdef` and `NamedTuple()` reach a non-vararg one.
  Fixtures `Vec3{T}` (name's branch) and `Flat3` (own branch) build from
  fields; `Halved` (optional argument on the name) states one. `Splatted` and
  `CallsFamily` removed; `RaisingDefault` is the name's non-vararg raiser.
- Seam 1 per alternative (a): no `called` field; build.jl back to base. The
  frame reads "a zero-argument method of `Some` threw while the build
  synthesized a probe value for `Some{Float64}`; a method ... instead".
- Seam 2 stands.
- code_map: `_states_default` named; `called` dropped.
- Round-2 runs: routed2.log, p07_mutants.log (list p07_list.jl),
  p07_overflow_{name,own}.log (Y1, Y2 alone; red off the exit).
- routed2 had one error, mine: the `Vec3{T}` fixture with an unbounded `T`
  makes the vararg `Vec3(xs::Real...)` more specific than the default
  `Vec3(a::T, b::T, c::T)`, so the test's own `Vec3(0.0, 0.0, 0.0)` recursed.
  Fixed by `Vec3{T<:Real}`, the idiom's usual spelling. The round's mutant
  results (p07_*.log) are void, since the control was red; rerun as p08_*.
- Note: inside `@testset` that overflow was caught and reported as an error,
  while inside a plain function (p04) it escaped the catch.
- Round 2 final: routed3 3522 exit 0 (build 555, diagnostics 1164; sweep
  156/63/118); p08 mutants control green, X01-X05, X07, Y3-Y5 red; Y1, Y2
  red each in its own process (the overflow caught by the testset as an
  error). Gate2 and examples2 below.
Redstone      | 11598  11598  12m10.4s
exit 0
     Testing RedstoneExamples tests passed 
exit 0
- D-505 citations: routed4 (build, diagnostics) below.
build         |  555    555  1m07.5s
diagnostics   | 1164   1164  2.9s
