# The base tick and the step bound: choosing a deployment's time quantities

*A companion explainer, not normative text. The ground truth is `design.md`
[§9.2][s9-2] (the deployment's time quantities), [§6.3][s6-3] (rates down the hierarchy),
[§10.5][s10-5] (spans, steps and the clock) and [§10.7][s10-7] (pacing), with decisions
[D-445][d-445], [D-449][d-449], [D-577][d-577], [D-578][d-578] and [D-579][d-579]. If this document and the design document
ever disagree, the design document wins. It answers one question. What does each
time quantity decide, and which one does a run change to get a shorter step?*

## 1. What each quantity is for

A deployment fixes two time quantities under every method, and two more under an
adaptive one. Each answers to a different party.

**`h_max` is the longest step the run may take,** and it is required. It bounds
three things at once. It bounds the integrator's step. It bounds the spacing of
the snapshots, and of the checks of events that are not localized. And it bounds
how long the run goes without meeting the outside, since root inputs land, a stop
is read and a paced run may wait at a step's start alone ([§2.2][s2-2], [§12.1][s12-1]).

**`Δt_base` is the discrete tier's schedule.** It is the tick every `Relative`
multiplier counts. A model that declares only ratios states no seconds, and this
keyword gives them, so such a model requires it. Where every discrete component
hangs from an `Absolute` entry, the keyword may be absent and the deployment
derives the base tick from those entries ([§9.2][s9-2]).

**`h_min` is the shortest step an adaptive method is asked to take,** and only
such a method reads it ([§10.2][s10-2]). It is a safeguard that few runs meet. Where the
keyword is absent it is about a millionth of `h_max` ([D-587][d-587]). Under the implicit
`Rodas5P` a long `h_max` can put that default above the time constant of a fast state.
The run then warns `StepFloor`, and a lower `h_min` cures it.

**`h_max_start` is the longest first step a run may take,** and only an adaptive
method reads it. Such a method estimates that step from the model where the run
starts ([D-590][d-590]). Where the keyword is absent it is `h_max`. A short one guards a
start at rest or in trim that nothing drives yet, which gives the estimate nothing
to go by. It leaves `h_max` free to be long. It is at least twice `h_min`, so a short
one beside a long `h_max` can need an `h_min` below the default.

`h_max` and `Δt_base` stand in no required ratio. [D-445][d-445] gives the reason. Tying
them together would make one quantity's choice constrain the other's.

A step ends at every due instant, one at which a discrete component is scheduled
to run. A span runs from one due instant to the next. A fixed-step method takes
a span in the fewest equal steps no longer than `h_max`. An adaptive one divides
the distance left in the span by its own proposal. Every step's end is a
boundary, and so is a localized event time `t*` inside a step, but the three do
not do the same work.

| At the boundary | Due instant | Step's end inside a span | `t*` |
|---|---|---|---|
| A step ends | yes | yes | no |
| Events are detected and a snapshot goes out | yes | yes | yes |
| Discrete components update | those due | none | none |
| Root inputs land and a stop is read, as the next step starts | yes | yes | no |
| `step!` counts it | yes | yes | no |

A base tick at which nothing is due is no boundary. A finer `Δt_base` therefore
adds no step by itself. A component that ticks every 10 ms, under
`h_max = 1//100`, takes 10 steps in 0.1 s on its derived base tick and 10 on a
base tick of 0.1 ms.

## 2. A shorter step

Under a fixed-step method the way to a shorter step is a shorter `h_max`. An adaptive
one also shortens its steps under a tighter tolerance. `Δt_base` is no substitute,
since every ratio in the model multiplies it. Halving it to halve the step would
also double every rate.

A shorter `h_max` adds steps, and each brings all that the middle column of the
table lists. Events are detected and snapshots go out at a finer grain. Staged
writes land at a finer grain too, and a caller that steps one at a time returns
more often. Two costs come with it.

- **The work outside the integration.** Each step drains the staging cells and
  reads the stop word. That costs tens of nanoseconds with no device attached, and
  it shows only in a small model.
- **The log.** It keeps a boundary per step until it is full. `log_every` thins it
  where the added boundaries are of no interest.

The number of waits of a paced run does not follow `h_max`. `lead` sets it, as the
first case below shows.

## 3. Three cases

**A paced run with a fast subsystem.** An operator flies a model whose fastest
controller runs at 200 Hz, and the landing gear needs steps of 1 ms.

```julia
sim = Simulation(model; h_max = 1//1000, Δt_base = 1//200)
...
run!(sim; pace = 1, lead = 1//100)
```

The discrete tier ticks every 5 ms, and each span of 5 ms takes five steps. The
pacer does not wait a thousand times a second. It computes steps in bursts and
waits once `lead` has passed on the schedule, 10 ms by default, so every tenth
start ([§10.7][s10-7]). `lead`, rounded up to whole steps, is then the longest that the
operator's input can sit unread. The step follows the physics and the exposure to
the operator follows `lead`, so neither has to compromise for the other.

**An adaptive method.** Here `h_max` is a ceiling and not the step.

```julia
Simulation(Longitudinal(); h_max = 1, algorithm = BS3())
```

The model is the tutorial's aircraft, let go at 55 m/s for 120 s. With nothing
discrete in it, no instant is due, and the method chooses each step from its
error estimate alone. It takes 302 steps. The longest is 0.67 s, so the ceiling
of 1 s shortens none. Under `h_max = 1//10` the run takes 1215 steps, about the 1200
that the bound alone would ask for. The bound then does the method's work. A
ceiling well above the steps that the accuracy needs leaves the choice to the
method. It still caps the spacing of the snapshots, and it keeps a run at rest,
where no error holds the step down, from taking one very long step.

The steps of such a run fall on no grid. Two runs that are to be compared at
common times declare those times, and no step crosses them ([D-579][d-579]):

```julia
init!(sim, condition; land_at = 0:120)
```

The run then publishes at each whole second and takes 446 steps, since each cut
costs the rest of a step. That is a declaration of the run and not of the
deployment. No step before the first cut one moves.

**Unequal spans.** Ticks with different offsets divide time into spans of
different lengths. Take two components with a period of 10 ms, one due 3 ms after
the other. The spans last 3 ms and 7 ms in turn. Under `h_max = 1//500`, a 2 ms
bound, the steps of the first two are these, in ms:

| Span | Steps |
|---|---|
| 3 ms | 1.5, 1.5 |
| 7 ms | 1.75, 1.75, 1.75, 1.75 |

The bound divides neither span, and no step is short for it. [D-449][d-449] chose equal
division because, at a given count, even steps have the lower truncation error.
So `h_max` can be picked for the accuracy or the stability it gives, without
regard to the schedule.

## 4. One measured example

The tutorial's autopilot runs its fastest controller at 200 Hz, on a base tick of
5 ms. Its deployment halves the plant's step to 2.5 ms:

```julia
Simulation(model; h_max = 1//400, Δt_base = 1//200)
```

| | `h_max = 1//200` | `h_max = 1//400` |
|---|---|---|
| Steps per span | 1 | 2 |
| Snapshots of a 60 s run of `autopilot` | 12001 | 24001 |
| The approach's wall time | 0.091 s | 0.166 s |

Every tick falls on the same instant under both, so the rates do not change. Over
chapter 5's 120 s climb the two runs share 24001 instants. The plant's five
outputs differ there by up to 1.7e-7, the largest gap in the altitude, in metres.
The longer step was accurate enough already. The approach is 727 s of flight, and
its wall time is the least of five runs on one machine.

The figures of sections 1, 3 and 4 are those of
`design/increments/20261227_step_loop/probes/time_quantities.jl`.

<!-- citation link definitions — generated by tools/linkify.jl; do not edit -->
[d-445]: ../log.md#d-445--advance-the-frame-through-boundaries-on-three-lattices
[d-449]: ../log.md#d-449--bound-the-step-by-h_max-and-take-each-span-in-equal-steps
[d-577]: ../log.md#d-577--run-the-loop-by-steps-and-remove-the-frame
[d-578]: ../log.md#d-578--require-h_max-and-count-a-run-on-the-base-tick-alone
[d-579]: ../log.md#d-579--end-a-step-at-t_end-and-at-the-instants-of-land_at
[d-587]: ../log.md#d-587--default-the-step-floor-to-a-millionth-of-the-step-bound
[d-590]: ../log.md#d-590--estimate-an-adaptive-runs-first-step-from-the-model-and-bound-it-by-h_max_start
[s10-2]: ../design.md#102-the-stepper-seam
[s10-5]: ../design.md#105-multi-rate-execution-sweeps-spans-and-the-clock
[s10-7]: ../design.md#107-real-time-pacing
[s12-1]: ../design.md#121-control-plane
[s2-2]: ../design.md#22-integration-and-inputs
[s6-3]: ../design.md#63-rates-down-the-hierarchy
[s9-2]: ../design.md#92-the-build-and-deployment-artifacts
