## Summary

All three rulings are applied in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1`, still at `5c7ae1ef`, nothing committed. The diff is now 5 files, +215/−36; `src/build.jl` is back to base.

All runs passed:
- **Routed runs:** 3522 of 3522, exit 0.
- **Gate:** 11598 of 11598, exit 0.
- **Examples:** 337 of 337, exit 0.
- **Mutants:** all 11 changed or new ones are red; the control is green.

The first rerun of this round had one error, and it was in my own fixture, not the code. `struct Vec3{T}` with an unbounded `T` makes `Vec3(xs::Real...)` more specific than the default constructor, so the test's own expected value `Vec3(0.0, 0.0, 0.0)` recursed. I changed the fixture to `Vec3{T<:Real}`, which is how the idiom is normally written. That rerun's control mutant was red, so I discarded all of its mutant results and reran everything. The figures below are from the clean rerun.

## Verdicts and the hunks that changed

**Seam 3: done as ruled.** A vararg method states no default, on both branches.
- `src/declare.jl`: new helper `_states_default(callee) = hasmethod(callee, Tuple{}) && !which(callee, Tuple{}).isva`. It gates both the type's own branch and the unparameterized name's branch.
  - Its comment says a vararg method takes any count of arguments and may recurse at none, and that keyword and optional-argument methods still count.
  - The comment above the fallback arm now says "where one states a default".
- `p06_which` confirms the helper's split. The promoting vararg reaches an `isva` method. A `@kwdef`, a keyword-only method, an optional argument, a partial `@kwdef` and `NamedTuple()` all reach a non-vararg method.
- `test/test_build.jl` fixtures:
  - New: `Vec3{T<:Real}` with `Vec3(xs::Real...) = Vec3(promote(xs...)...)`, which goes through the name's branch.
  - New: a non-parametric `Flat3` with the same idiom, which goes through the type's own branch.
  - New: `Halved(a = 0.25)`, an optional argument on the name, which still states a default.
  - New: `RaisingDefault() = RaisingDefault(sqrt(-1.0))`, the name's non-vararg method that throws.
  - Removed: `Splatted` and `CallsFamily`.
- `test/test_build.jl` tests:
  - New testset: "a vararg method states no default, on the type's own branch and on its name's, and the chain goes on (§9.3, D-503)". It asserts the `isva` facts, that `Vec3{Float64}` builds from its fields at both scalars, that `Flat3` builds and is its own lift, and that `Halved` takes its default.
  - The name's-throw assertion now uses `RaisingDefault`, which is framed at the declared type with a `DomainError` cause.
  - The throwing `T()`'s remedy is still pinned, by the partial-`@kwdef` build test (`PartialDefault`) and the rendering test.
- No other test pinned a vararg constructor as framed. The previous increment's F8 test is rendering-only, on a synthetic `Some{Float64}` payload.

**Seam 1: alternative (a), as ruled.** The `called` field is gone, along with its copies in `cell_layout` and `at_component`, its tests and its mutants.
- The frame now reads, at a root input: "root input `pilot`: a zero-argument method of `Some` threw while the build synthesized a probe value for `Some{Float64}`; a method `probe_value(::Type{Some{Float64}})` can state its probe value instead (§9.3, §13.2)".
- Under a component it reads: "`a/b`: a zero-argument method of `Some` threw while the component's code called the probe-value chain for `Some{Float64}`; …".
- The comment above `_probe_value_frame` says the frame names a zero-argument method by the name the two share.
- `test/test_diagnostics.jl`: the `called` entry left the kinds list, and the two rendering assertions use the new sentence.

**Seam 2: unchanged.**

**`design/code_map.md`:** declare.jl's bullet now names `_states_default` beside `_call_default`; diagnostics.jl's bullet drops `called`. The battery ran clean.

## Figures

| Run | Base (`5c7ae1ef`) | Round 1 | Now |
|---|---|---|---|
| Routed total | 3495 | 3523 | 3522, exit 0 |
| `build` | 528 | 552 | 555 |
| `diagnostics` | 1164 | 1168 | 1164 |
| Dual sweep (covered / skipped / refused) | 155 / 63 / 118 | 156 / 63 / 119 | 156 / 63 / 118 |

- **Sweep:** `Attitude` is the one new covered fixture; removing `CallsFamily` took back the extra refusal.
- **Gate:** 11598 of 11598, exit 0, 12m10s.
- **Examples:** 337 of 337, exit 0.

## Mutants

Harness: `p05_mutants.jl`. Each mutant runs `test_build` and `test_diagnostics` whole.

| # | Edit | Result |
|---|---|---|
| X00 | control, no edit | green |
| X01 | name's branch removed | red |
| X02 | name consulted before the type's own | red |
| X03 | name's value kept whatever its type | red |
| X04 | name's other type made a `:wrong_type` miss | red |
| X05 | name's throw falls to the fields | red |
| X07 | name's catch frames the chain's miss | red |
| Y1 | name's branch uses plain `hasmethod` (filter removed), run alone | red: one error, the stack overflow |
| Y2 | type's own branch uses plain `hasmethod`, run alone | red: one error, the stack overflow |
| Y3 | filter also refuses keyword methods | red |
| Y4 | frame spells `` `P()` `` again | red |
| Y5 | throwing `T()`'s frame names no remedy | red |

- **Retired:** X06, X08, X09 and X10, which pinned the `called` field.
- **Y1 and Y2:** I ran each in its own process, as you asked. Neither killed the process; the overflow surfaced as a test error.
- **The overflow and `@testset`:** inside `@testset` the `StackOverflowError` was caught and reported as a test error. Inside a plain function's `try` (`p04`) it was not caught. So it is caught in some places and not in others; I did not dig further.

## Left alone

- §9.3, D-503, Appendix C and §13.2 are yours, as agreed.
- The `MissingProbeValue` remedy "a zero-argument constructor `X()`" is still true, though a vararg `X(xs...)` would not satisfy it now. I left the wording unchanged.

## Files

All in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_x1_probes/`:
- **Probe:** `p06_which.jl` / `.out`
- **Mutant lists:** `p07_list.jl`, `p07_overflow_name.jl`, `p07_overflow_own.jl`
- **Logs:** `routed3.log`, `p08_mutants.log`, `p08_overflow_name.log`, `p08_overflow_own.log`, `gate2.log`, `examples2.log`
- **Notes:** `notes.md`, now with M4 appended
- **Superseded:** `routed2.log` and `p07_*.log`, from the run with my broken fixture
