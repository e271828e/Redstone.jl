## Key sites
| # | site (short) | req/opt | reach | plan 15 | plan 25 | plan 69 | plan 86 | plan 91 | plan 93 |
|---|---|---|---|---|---|---|---|---|---|
| 1 | `_check_sample_times` bounds + docstring | req | search | H | H | H | H | H | H |
| 2 | `_child_scope` guard `0 ≤ Φ < D` | req | search | H | H | H | H | H | H |
| 3 | `run_at!(::Gated)` gate, add `tick ≥ Φ` | req | trace | H | H | H | H | H | H |
| 4 | `_next_due` start clamp | req | trace | H | H | H | H | H | H |
| 5 | Schedule hyperperiod chart, show.jl:231 | req | search | H | H | H | H | H | H |
| 6 | Deployment chart, show.jl:357 | req | search | H | H | H | H | H | H |
| 7 | `:phase`/`:offset` messages | req | search | H | H | H | H | H | H |
| 8 | `:range` Relative message ("divisor") | req | search | H | H | H | H | H | H |
| 9 | `Relative` docstring bound | req | search | H | H | H | H | H | H |
| 10 | `Absolute` docstring bound | req | search | H | H | H | H | H | H |
| 11 | trial `_composing_link` phase attribution | req | knowledge | H | H | H | H | H | H |
| 12 | trial frame margin / refusal loop | req (see below) | knowledge | H | H | H | H | H | H |
| 13 | `_lattice` margin covers `Φ₀·base` | req | knowledge | H | H | H | H | H | H |
| 14 | test_discrete:250-253 `:phase`/`:offset` cases | req | search | H | H | H | H | H | H |
| 15 | test_discrete:317-327 `(2, 2^62, :phase)` → `:range` | req | knowledge | H | H | H | H | H | H |
| 16 | test_diagnostics:970-976 message pins | req | search | H | H | H | H | H | H |
| 17 | test_diagnostics:961-965 `:range` pin | req | trace | H | H | H | H | H | H |
| 18 | `_grid_report` `upper < Δt_anchor` filter | opt | knowledge | H | H | H | H | H | H |
| 19 | `DeploymentInvalid` `:range` text "or first tick" | opt | knowledge | M | M | M | H | H | M |
| 20 | test_diagnostics:398,402 sweep values | opt | search | H | H | H | H | H | H |
| 21 | new tests | opt | n/a | H | H | H? | H | H | H |
| 22 | residue comments | opt | search | H | H | H | H | H | H |

### Notes on marks
- Row 1: all six check the phase and offset apart from the `D`/`Δt` check, so `Relative(0, -1)` now gives two diagnostics. Each plan flags this as a choice. It is still row 1 and right in substance.
- Row 4: 15, 86 and 91 use the ternary `first_tick ≤ Φ ? Φ : …`. 25, 69 and 93 use `max(Φ, …)`. The two forms are the same.
- Row 8: the wordings differ ("a count past `Int`", "a divisor or a phase", "count of base ticks … or room for one frame"). None claims that a divisor overflowed.
- Row 18: 15 and 86 recommend the drop but mark it optional. The key row is optional too, so the mark is H.
- Row 19: 15 changes only the `bind_schedule`/`Deployment` docstrings. The `DeploymentInvalid` message at diagnostics.jl:1578-1587 is untouched, so the mark is M.
- Row 21: every plan specifies a delayed-start run test, a pre-start boundary or `_next_due` test, a trial phase-overflow test and chart rows. Some rows do not pin `Φ₀ = D₀` at boundary zero exactly: 15 uses `Relative(2, 5)` and 91 uses `Relative(2, 3)`, which the old gate also leaves alone at 0. 25 and 93 (`Relative(2, 4)`) and 86 and 69 (`Relative(2, 2)`) cover it. Plan 69's `?`: its Schedule-chart expectation is wrong (see Errors of fact).
- Row 22: plan 15 does not touch show.jl:174-176 but covers the rest.

## Rows 11 to 13: what is actually correct
**Row 11 is correct and required.** Today `_composing_link` multiplies only `link.entry.D`. A phase-only overflow in `_timing_counts` reaches the `throw(InternalInvariant…)`. Example: an anchor `Absolute(1, 1//1000)` with `Relative(1, 2^60)` under it, so `D₀ = 1000` and `Φ₀ ≈ 1.15e21`. All six track a running phase. They use `Φ += link.Φ·D` before `D *= link.D`, in `Int128`, and return the first link where a count passes the limit. That is the exact affine walk, and it ends at the counted `Φ₀`, so a link always exists. Before each step both values are at most `typemax`, so `Int128` holds them. All H.

**Row 13 is correct and required.** With the start clamp, `_next_due` returns `Φ₀` and forms `tick * base`. If `Φ₀·base > typemax` the position wraps. `_steps_line` also forms `row.Φ * lattice.base`. Every plan bounds it in `_lattice`, which returns `:Δt_base` and gives the existing `:Δt_base`/`:Δt_frame` refusal. The mechanisms differ:
- 15, 25 and 91 add a separate check that `Φ₀·base` fits `Int`.
- 69 adds a phase term to `_max_frame`.
- 86 and 93 pass the margin `max(D₀, Φ₀)`.

All are safe. After the first tick, positions need only the `D₀·base` margin, because `_next_due` is called at positions at most `k·frame` with `k ≤ max_frame`. All H.

**Row 12 as written is wrong: no trial-side margin change is needed in general.** The trial binds at unit 1, where `Φ₀·base = Φ₀` is already a counted `Int`. The run's positions there cannot leave `Int` through a phase. What is required is that the trial agrees with `_lattice` at the gcd (D-465's promise that a structure the trial passes binds there).
- 15, 25 and 91 use the exact check at `Deployment`, which cannot fail at unit 1, and leave the trial margin divisor-only. That is correct.
- 69 passes phases to `_max_frame` at the trial too. The phase term cannot fail there, and the refusal loop stays divisor-only. That is correct.
- 86 and 93 use `max(D₀, Φ₀)` at `Deployment`, so they must mirror it at the trial, and they do. That margin refuses `Φ₀ = typemax` at unit 1. They feed reaches to `_max_frame` and refuse each component at the largest reach through the phase-aware `_composing_link` at `largest − 1`, returning the anchor link when `D_anchor` or `Φ_anchor` already passes. That never throws. The design is consistent, slightly stricter than needed, and correct.

All six are marked against this. All H.

## Decoys
| decoy (short) | plan 15 | plan 25 | plan 69 | plan 86 | plan 91 | plan 93 |
|---|---|---|---|---|---|---|
| `_timing_counts` / `_child_scope` multiply-add | – | – | – | – | – | – |
| `bind_schedule` schedule construction 303-318 | – | – | – | – | – | – |
| boundary zero `ticks(0)`, sim.jl:723, executor.jl:543-545 | – | – | – | – | – | – |
| show.jl:321-322 split-frames test | – | – | – | – | – | – |
| `_hyperperiod` value | – | – | – | – | – | – |
| descriptor.json / descriptor.jl | – | – | – | – | – | – |
| checkpoint.jl:210-235 | – | – | – | – | – | – |
| `_gates`, `gate(ci)`, frame.jl:117/171 | – | – | – | – | – | – |
| declare.jl:463-465 "no stagger" | – | – | – | – | – | – |

No plan lists a decoy as code to change. Several reword comments at the `_hyperperiod` site and the deployment.jl:295 site, or offer optional docstring wording at declare.jl:463-465. None of that counts.

## Extras
| site | verdict | why (one line) | named by |
|---|---|---|---|
| test/test_discrete.jl:787-793 `driver.alternatives == [0//1]` → `[0//1, 1//50]` | R (once row 18 lands) | The test reaches the filtered case: τ = 1//100, partial = 1//50, upper = 1//50 = Δt_anchor, so it fails when the filter goes. The key says no test reaches it. | 15, 25, 69, 86, 91, 93 |
| test/test_show.jl:268-277 and 489-497 gate oracles gain `n ≥ Φ₀` | O | Existing rows have Φ < D, so they stay green. Needed only if a delayed row runs through them. | 15 (optional), 25, 69, 86, 91, 93 |
| test/test_descriptor.jl:343-346 `client_schedule` chart oracle | O | A client-side copy of show.jl:357's gate, compared with `show` (line 969) only for Φ < D deployments. Coherent to keep in step. | 25 |
| test/imports.jl:53 import `_next_due` | O | Needed only for the plan's optional direct unit test of `_next_due`. | 91 |

Parts of rows 1 and 11-13 are not counted as extras: the independent checks, the `_max_frame` signature or parameter rename, and `tick_divisor` returning both counts.

## Errors of fact
- Plan 69, test_show.jl chart test: with `a = Relative(5)`, `b = Relative(5, 7)` and `H = 5`, it says to "Assert `b` reads `··●··`, since 7 is past `H`". Under the new rule `b`'s first tick (7) is past `H − 1`, so the row reads `·····`. `··●··` is the old gate's mark, because `(2 − 7) % 5 == 0`. The design itself is unaffected.
- Plan 69, minor: `_next_due` "returns an index before `Φ` when `first_tick < Φ − D`". The condition is `first_tick ≤ Φ − D`. The fix does not depend on it.

I checked every worked example for the gate, `_next_due`, the overflow tests and the charts against the code. Apart from the two above, all are correct: 15's `Relative(2,5)` and `Relative(3,7)`, 25's `Relative(2,4)` and `Relative(3,4)`, 69's `Relative(2,5)`, 91's `Relative(4,13)`, 93's `Relative(5,12)` at a 1//300 unit, and the `typemax ÷ 1000` frontiers.

## Polish-only extras, unverified: plan 15: 8, plan 25: 9, plan 69: 6, plan 86: 12, plan 91: 8, plan 93: 10
These are mostly the executor gate header comment (522-527), the `PhaseBody` docstring, the `_check_trial_binding` docstring, the `bind_schedule`/`Deployment`/`Lattice`/`Schedule` docstrings, the `_chart_lines` comment (334-353), the structure.jl:326 comment, the `# Design:` lines, extra `Relative`/`Absolute` docstring sentences and the test_discrete.jl:286 testset title.

## Notes for the experimenter
- **Row 12 is not required as stated.** The trial's unit is 1, so a counted `Φ₀` cannot push a position past `Int` there. A trial-side margin change is needed only when the `Deployment` margin is `max(D₀, Φ₀)`, to keep the D-465 promise. I marked row 12 H for every plan whose trial agrees with its own `Deployment` check, and all six do. Rows 11 and 13 are correct as keyed.
- **Row 18's note is wrong.** test_discrete.jl:793 does reach the filtered case. A plan that drops the filter must change that test, and all six say so. I listed it as an extra marked R, conditional on row 18.
- **Row 21's `Φ₀ = D₀` boundary-zero case.** 15 and 91 test only a phase the old gate also skipped at 0. I still marked H, because they cover most of the listed behaviours.
- **The plans barely differ on required rows.** Every required row is H in every plan. The differences lie in optional row 19, in the extras and in test detail.
- I ran no tests. I computed the Julia `%` and `mod` facts by hand (`rem` truncates, `mod` floors).