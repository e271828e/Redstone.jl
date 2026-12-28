# Dormand–Prince 5(4): the increment's notes

`DP5` is a second adaptive method, for offline studies of smooth models. The user ruled
its audience and its shape on 2026-12-22. On 2026-12-27 two sessions read those rulings
again after the frame's removal, and the user accepted the six points that came out of it.
This file replaces the notes of 2026-12-22, whose text is at `76ca442b`.

## State, 2026-12-27

- On the branch `dp5`, with its worktree in `../Redstone.jl-worktrees/dp5`.
- Prototyped, with chapter 3, its mutants run and its performance compared, at `e7ba3868`.
- Reviewed cold at `a3ecb907`, with the gate green on both runs, 16424 assertions each. The six
  findings are accepted, none of them a defect of `src/`. Their fixes are next, then the docs.
- The spec and the log are untouched.
- The figures of the opening come from a scratch patch, `probes/scratch.patch`, against
  `76ca442b`. The probes that read `PLAIN_HERMITE` or `SCALED` need it.

## Why

D-461 left Dormand–Prince to wait "for the offline study that wants it". The user now
wants it, before the first release. The audience has a smooth continuous model, few or no
ticks and a tight tolerance, and runs offline. The framework serves that user too, beside
its focus on hybrid systems and real-time determinism. Its convenience on models of many
components outweighs what it gives up against a bare differential equations package.
§10.2's "case for low order" argues from the home domain alone, so the new entry records
this second audience.

## The rulings

1. **`DP5` comes before the first-step estimate and the shortened-step rule.** It takes
   today's starting bound with its own exponent, `0.8·reltol^(1/5)`. The estimate retires
   that bound for both methods. Its place above the release in `pending.md` is condition
   enough. Until then `DP5`'s docstring carries `BS3`'s warning on the first attempt, and
   says that the stages reach farther.
2. **The token is `DP5(; reltol = 1e-3, abstol = 1e-6)`, with `proposes(::DP5) = true`.**
   The defaults are `BS3`'s, since two tokens with different defaults surprise. The
   docstring says that equal tolerances do not give equal errors. Its tolerances are
   refused as `BS3`'s are.
3. **It is one more tableau of `RKStepper`, and no new stepper.** The `Model`'s side of
   the seam does not change.
4. **The controller's constants stand beside the tableau, read by the method's type.** They
   are the method's identity (D-461), so they have one home. The order is held as an
   integer, which gives the shortened-step rule its exact power later. `DP5` has the order
   5 and the gains 0.17 and 0.04, and `BS3` keeps 3, 0.7/3 and 0.4/3. Safety, growth,
   shrink and the memory floor stay shared.
5. **The roots become powers, `err^(-1/order)`, for `BS3` too.** One expression then
   serves both orders.
6. **The dense output is the method's own fourth-order extension**, the cubic Hermite plus
   a quartic term, `θ²(1−θ)²·h′·Σ dᵢkᵢ`. It reuses the stages, so it evaluates nothing
   (D-534). Its weights are one more entry of the tableau. `RK4`, `Heun` and `BS3` keep
   their dense output to the bit.
7. **The default localization width stays**, a millionth of the step's length (D-582).
   §10.4 is to say that the width bounds the worst case. An event fires up to that width past
   its crossing, and the error it leaves in the state is in proportion to the delay. A user whose
   tolerance is tighter than that error sets `localization_abstol`. The advice does not depend
   on the method, so it goes in §10.4 and on that keyword of `Deployment`'s docstring,
   with a pointer from `DP5`'s. No threshold is given, since it depends on the model.
   - To first order the error is the delay times the difference of two derivatives, the old one
     carried through the handler's reset and the new one. With no reset it is the delay times the
     derivative's jump.
   - The first wording of this ruling had the jump alone, and the cold review refuted it. A
     ball that bounces under gravity has no jump in `v̇`, and firing late by `δ` still leaves
     its speed off by `2gδ`.
8. **The last stage is not the next step's first, and it is not handed to the localization
   loop**, as D-461 left both. An accepted quiet step then costs about one evaluation in
   six over a bare package.
9. **The precompile workload gains a `DP5` run** beside `BS3`'s.
10. **Chapter 3 of the tutorial flies its adaptive steps under `DP5`, in place of `BS3`.** The
    user asked for it on 2026-12-27, which reopens that one section of a closed chapter. The
    page still compares no methods. `examples/test/test_longitudinal.jl` pins its figures.

Rejected on 2026-12-27, beyond what D-461 and D-582 reject already:

- *The constants as fields of `StepController`:* three bare numbers in each call of
  `bind_stepper`, away from the tableau they belong to.
- *A tighter default `reltol` for `DP5`:* it hides behind the token's name.
- *A default width that depends on the method or its tolerance:* one keyword would have two
  meanings, and no rule turns a tolerance on the state into a time without the two
  derivatives.
- *The plain cubic Hermite:* the figures below.
- *The estimate as a stated condition of the release:* `pending.md` says it already.

## The prototype's choices, ruled by the coordinator

- **The constants are a function beside the tableau**, `_control_constants(::Type)`, which gives
  the order and the two gains. Rejected: one more entry of `_tableau`, which only generators
  read, at compile time. A reversal touches that function and two lines that call it.
- **`DP5` has a `dense!` of its own**, which calls the generic Hermite and adds the quartic term.
  Its weights are the entry `d` of `DP5`'s tableau alone. Rejected: one generated `dense!`
  for every method, a branch and three `d = nothing` for one user. Over 2000 random sets of
  stages the other three methods' output is the old one to the bit.
- **The two tokens share one check of their tolerances**, which takes the method's name.
- **The workload runs its keyword sets by `foreach`.** A `for` over four types infers none, and
  the precompiled code then loses 9 methods to other packages, which `test_precompile.jl`
  catches.
- **`_starting_bound`'s docstring names `ode23`'s rule alone.** That `ode45` has the same one was
  not checked against a source.

## The commits

1. The constants beside the tableau, and the powers. The suite passes, and one pin alone
   changes, `test/test_adaptive.jl:234`. It compares the starting bound with `8e-6` by
   `==`, and the power is an ulp away. The comparison becomes `≈`, as the line above it.
2. `DP5`, with its tests, its docstring and the workload.
3. Chapter 3 and its pins.

The spec, the log and the companions follow, by step 6 of the pipeline.

## What the tests show

- **The method.** Order 5 under equal steps, and the error proportional to the tolerance
  under the integral gain alone. One attempt's estimate and shrink in literals.
- **The dense output.** Its error inside a step falls as h⁵. A localized event with a known
  crossing time lands on it.
- **The seam's claims, under `DP5`.** No allocation in `attempt!` and `dense!`, at `Float64`
  and at `ServiceDual`. A `Dual` run takes the `Float64` run's steps. A run restored from a
  checkpoint is bit-identical. One test covers the start, which is temporary.
- The `Model`'s side, the shaping and the floor, needs no copy.

## Figures

All are from the scratch patch, on models of one to five states. `probes/conditions.jl` proves the orders
in rational arithmetic: 5 for the solution, 4 for the embedded one, 4 for the extension and
3 for the cubic Hermite.

`probes/behave.jl`, the Kepler orbit of eccentricity 0.6 over 5 periods, position error at
the end:

| `reltol` | `BS3`, derivative calls | error | `DP5`, derivative calls | error |
|---|---|---|---|---|
| 1e-3 | 1320 | 2.1e-2 | 686 | 1.05 |
| 1e-5 | 5616 | 7.1e-5 | 1295 | 1.1e-2 |
| 1e-7 | 25696 | 1.3e-6 | 2940 | 3.4e-6 |
| 1e-9 | 119712 | 1.0e-8 | 6846 | 1.8e-7 |

The tutorial's flight, with `h_max` at 1 s, against `RK4` at 1/200 s. At 1e-3 `BS3` takes 303
steps to a gap of 9.8e-4 m/s in the final airspeed, and `DP5` 205 to 1.2e-6.

`probes/sweep.jl`, an oscillator with one localized bounce, the state's error at t = 2.
Median and worst over 24 phases of the crossing in the step. "Tight" is
`localization_abstol = 1e-14`.

| `DP5` at | default width | tight | tight, plain Hermite |
|---|---|---|---|
| 1e-5 | 3.5e-6, 4.8e-6 | 3.6e-6, 4.8e-6 | 3.5e-5, 6.1e-5 |
| 1e-7 | 4.5e-8, 1.1e-7 | 4.5e-8, 4.9e-8 | 7.3e-7, 1.3e-6 |
| 1e-9 | 4.9e-10, 8.5e-8 | 4.7e-10, 5.1e-10 | 1.8e-8, 2.9e-8 |
| 1e-11 | 1.0e-9, 3.7e-8 | 4.9e-12, 5.3e-12 | 4.4e-10, 6.7e-10 |

- The root-finder usually ends far inside the width, so the median hides the loss until
  1e-10. The worst phase shows it from 1e-7. `BS3` shows it at 1e-9, 3.2e-9 against 2.3e-9.
- The plain Hermite costs 4 times the median error at 1e-4 and 90 at 1e-11.

`probes/start.jl` and `probes/replay.jl`, the first attempt. The largest state that its stages
try on a unit oscillator is 49 under `BS3` and 1300 under `DP5` at an `h_max` of 10 s, and 450
and 1.2e6 at 30 s. A tank draining through a `sqrt` throws there from an `h_max` of 15 s
under `BS3` and 12 s under `DP5`.

`probes/ticks.jl`, the shortened-step rule under ticks. It saves `DP5` at most 15% of its steps,
and under 7% in every other case.

`probes/tutorial.jl`, the powers. The flight keeps its 303, 453 and 875 steps, and its
final airspeed moves by at most 3e-9 m/s, so no figure of the tutorial changes.

The whole suite ran on the scratch patch, in two parts, and the pin above alone failed. The
example's 350 assertions pass. None of them runs `DP5`.

`probes/chapter3_page.jl`, chapter 3's flight by the page's own functions, `h_max` at 1 s:

| `reltol` | `BS3`, steps and gap | `DP5`, steps and gap |
|---|---|---|
| 1e-3 | 303, 1.247e-3 m/s | 205, 5.694e-5 m/s |
| 1e-4 | 453, 4.13e-4 m/s | 226, 2.677e-6 m/s |
| 1e-5 | 875, 6.15e-5 m/s | 287, 1.820e-7 m/s |

The short period bounds `DP5`'s steps, not the tolerance. A `reltol` of 1e-2 still takes 197
(`probes/chapter3.jl`). By `probes/stability.jl` a step over 0.623 s makes that mode grow under
`DP5`, and the median step after 10 s is 0.607 s. The limit is 0.482 s under `RK4` and 0.457 s under
`BS3`. Single steps are longer, one of them 1 s, and the error test shortens the next ones.

The workload's `DP5` run, six repeats a tree. It adds 1.9 s to the 20 s of the package's
precompile and 5.9 MB to its image of 57 MB. Without it a user's first `DP5` run compiles for
3.3 to 4.2 s, and with it for 6 to 8 ms. The load and a first run under `RK4` did not change.

**The performance comparison**, `76ca442b` against `e7ba3868`, by `design/tools/bench` on a quiet
machine. No row of the first run was marked, the largest change being 1%, and no step
allocates. Of the 11 rows of the step one was marked, `types_1`, 116.9 ns to 118.8. The repeat
on fresh installs did not mark it, at 118.2 and 120.2, so by the rule it is no loss.

The tool times `RK4` alone. `probes/bs3_step.jl` times a `BS3` step, over 8 processes a tree in turns, by
the tool's rule for a mark, at most 4 of 64 pairs the other way:

| Case | old | new | pairs the other way |
|---|---|---|---|
| history, no ticks | 157.5 ns | 159.7 | 11 |
| a tick before each step | 181.4 ns | 185.3 | 16 |
| a kinked flow | 184.1 ns | 185.7 | 23 |

None is marked. All three lean one way, and a power does cost more than `cbrt`, by 4.5 ns in a
rejection's `_decide!`, so a loss of 1% to 2% is likely real. Ruling 5 accepts it for one
expression that serves both orders.

**The mutants.** All 22 of `mutants_dp5.py` were caught. `checkpoint_drops_the_memory` was caught by
the wrong pin, since the replay test took its checkpoint on a tick, which clears the memory.
`e7ba3868` moves it off the tick. The gap was older than this increment.

**The review's mutants**, `mutants_dp5_review.py`. 21 of 23 were caught. One survivor showed that no
test gave two bad tolerances at once, and the fixes add it. `workload_without_dp5` is accepted, since
`test_precompile.jl` runs the workload itself and cannot see what it leaves out. The `DP5` row of
`design/tools/bench/first_session.jl` shows that cost.

## What the docs owe

- §10.2: the in-house backends, and the second audience in "the case for low order".
  §10.4: the interpolant, and the width by ruling 7. The glossary's "interpolant". Appendix B.
- The log: a new entry, with annotations on D-018, whose Rejected list holds
  solver-matched interpolants, on D-461 and on D-582. Its divergence on the shrink after a rejection
  extends to `DP5`, with 1/5. The entry cites OrdinaryDiffEq's constants, read in the depot at
  `OrdinaryDiffEqLowOrderRK/Q09W3` and `OrdinaryDiffEqCore/EFb0b`. That `dopri5` has the same
  ones was not confirmed.
- The companions: `step_walkthrough.md` (lines 195 and 272, and section 5, whose two quoted blocks
  hold `cbrt` and names that are gone), `time_quantities.md` (96 to 104, `BS3`'s figures on the tutorial's
  flight), `localization_validation_walkthrough.md` (53 and 116 to 121) and
  `store_at_rest_walkthrough.md` (373 to 376). Also `design/tools/gloss_table.md`, the
  interpolant's row, and `roadmap_variable_step.md`, where the method is still wanted.
- D-534 takes a pointer too, since it reasons from the generic Hermite.
- `pending.md`: the estimate's bullet says that it covers both methods, with the root of the
  method's order, and retires the starting bound and the docstrings' warnings. It no longer
  owes the move from `cbrt` to a power. The shortened
  step's says that the power is the order.
- The user guide's bullet, on offline studies. `h_max` sets the default floor, 1 ms at
  1000 s, so a long bound can meet `StepFloor` at a fast transient. The budget of
  localizations is a step's, so long steps over frequent events spend it, and a shorter
  `h_max` is the cure. When order 5 pays, and when a kinked model starves it. Regular
  output is `land_at`, and the log is uneven without it.

The inspector owes nothing. It reads the algorithm's `text` and `proposes` alone
(`RedstoneInspector.jl/frontend/src/lib/timing.ts`).

## Out of scope

- Any reuse of the last stage.
- The first-step estimate and the shortened-step rule, which are their own items.
