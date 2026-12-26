# The floor as an adaptive run's first step: the increment's notes

The rulings here come from a design discussion with the user on 2026-12-22,
which began as a proposal for Dormand–Prince 5(4). That method's notes are
`design/increments/20261222_dp5/notes_dp5.md`. This item comes first, and
the other builds on it.

## State, 2026-12-26

- Withdrawn before its prototype. The user prefers an estimate of the first step, by
  Hairer's rule or another, and that item takes this one's place in `design/pending.md`.
  The rest of this file stands as background. "What lost" rejects Hairer's estimate for
  its evaluations before the first step and its default at rest. The estimate of
  2026-12-23 answers both, and the item's bullet says where it is.

## State, 2026-12-22

- Agreed in principle. Not prototyped and not ruled. Nothing in the spec,
  the log, `src/` or `test/` has changed.
- The prototype's probe of the start's cost comes before the ruling. Its
  questions are listed below.
- The code was read at `55170d09`.

## Why

Today the first proposal after `init!` is infinite (§10.2, D-461). The
first attempt takes what `h_max` and the span allow. Under a coarse frame
and no `h_max` that is the whole frame.

That attempt is rejected when its error is too large. The rejection comes
late, though. The error estimate is a weighted sum of every stage's
derivative, so the attempt evaluates the model at each stage point first.
Under a huge `h` those points are far from any state the run will visit.
Three things can happen there.

- The model returns garbage or a `NaN`. The estimate is huge or nonfinite,
  and the attempt is rejected at the strongest shrink. This case is fine.
- The model throws. Julia throws where Fortran returns a `NaN`: `sqrt` or
  `log` of a negative, a table lookup out of range, an integer conversion.
  A throw is not a rejection. It ends the run as a failure. `BS3`'s
  docstring names this hazard and advises `h_max`.
- The estimate is small by accident. It is reliable only where the
  method's error expansion holds. This is thought unlikely, and no example
  is known.

After a rejection the step shrinks by five times at most. A step that must
fall from 1000 s to 0.01 s needs seven rejections, the whole attempt
budget, and the `Model` then takes a step at the floor under `StepFloor`.
D-461 measured this on a Kepler orbit and added the starting bound, which
caps the first rejection's proposal from the first stage. The bound has a
gap. A vanishing derivative gives none, and a run that starts from trim
has one.

So `h_max` guards the first attempt against a throw and against a spent
budget, never against a wrong answer. The hazard falls on a run under a
coarse frame, which is the offline use `DP5` is meant for. Advice in a
docstring helps only those who read it.

## The shape

`reset_stepper!` puts back a proposal of zero, where it puts back an
infinite one today. The `Model` already clamps a proposal below `h_min` up
to the floor (§10.2, D-460). So a run that `init!` opens takes its first
step at the floor, and the controller grows the step from there, by ten
times a step at most.

```julia
# in `BS3` as it stands at `55170d09`
bind_stepper(algorithm::BS3, ::Type{T}, n_x::Int) where {T} =
    BS3Stepper{T}(algorithm.reltol, algorithm.abstol, ntuple(_ -> zeros(T, n_x), 6)..., 0.0, 0.0)
reset_stepper!(stepper::BS3Stepper) = (stepper.proposal = 0.0; stepper.memory = 0.0; nothing)
```

What follows from it:

- No evaluation is needed before the first step, and the seam does not
  change.
- The first step is the floor's step, not `h_min` exactly. The shaping
  rule divides the distance to the next mandatory instant into equal
  steps, so the floor's step lies between `h_min` and just under twice it.
- It holds for a run that `init!` opens. A restore hands the proposal
  back, so a restored run continues at the step it had.
- The checkpoint pair keeps its type. The starting state is a proposal of
  `0.0` and a memory of `0.0`.
- A step accepted at the floor files nothing. `StepFloor` still marks a
  step rejected there, or one the budget sent there.

What retires:

- `_starting_bound`, the `starting` flag in `attempt!`, and
  `BS3_START_FRACTION`.
- The test of the starting bound in `test/test_adaptive.jl`.
- D-461's bullets on the infinite first proposal and on the starting
  bound, which become superseded positions.
- §10.2's sentences on the unbounded first proposal and the starting
  bound.
- The paragraph of `BS3`'s docstring on the first attempt.

## What lost

- **The starting bound applied before the stages**, the rule of MATLAB's
  `ode45`, which `_starting_bound` already computes. The stepper computes
  the first stage inside `attempt!`, after the `Model` has fixed the
  length. D-461 rejected the early rejection, since the `Model` commits a
  rejected attempt at the floor and an early return has written no trial.
  A third outcome of `attempt!`, "declined", would cure that. It changes
  the seam: §10.2's step protocol, the `Model`'s attempt loop, the
  cursor's attempt count and the test stubs. It also leaves the gap above.
  A start from trim gives no bound, and that is the common start here.
- **Hairer's estimate, with its second evaluation.** D-461 rejected it. It
  needs evaluations `propose` cannot make, and a default rate for a start
  at rest. It is the bound above with more machinery.
- **A throw caught in the stepper and taken as a rejection.** It would
  report a bug in the model as a short step, and the error would surface
  later or never.
- **Today's start, with the advice to set `h_max`.** It is the best start
  in the home domain, where a tick-capped span takes one attempt. It
  leaves the hazard on the offline user.
- **An optional first-step keyword.** It would cure the coupling to
  `h_min` weighed below. Nobody asked for it, so it is not added.

## The costs weighed

None of the figures below was measured. They are counts from the rules.

- **The ramp.** Its length is about `log₁₀` of the natural step over
  `h_min`. From a floor of `1e-6` s to a step of 1 s that is six or seven
  steps. From `1e-10` s to `1e-1` s it is nine or ten, about seventy
  evaluations under `DP5`, once per `init!`.
- **Against a long run** it is nothing. A 100 s run at a step of `1e-1` s
  takes 1000 steps, so the ramp is 1%.
- **Against many short runs** it shows. A 1 s run of ten natural steps
  doubles. A sweep of short runs from fresh conditions pays it each time.
  Runs restored from a checkpoint do not.
- **Against today's start** the gap is smaller than it looks. Today's
  start costs one to three attempts where the starting bound works. From
  rest under a 1000 s frame it costs seven, with far stages.
- **The home domain pays.** A tick-capped span of 20 ms takes one step at
  the start today, and about five under this shape, once per run. Every
  `BS3` trajectory changes, and the tutorial's quoted figures may.
- **Accuracy is untouched.** Every step still passes the error test. At
  `1e-10` s the estimate is at roundoff level, so each step passes and
  proposes ten times more.

Two drawbacks were discussed at length.

**The cluster of boundaries at `t₀`.** The log gains the ramp's
boundaries.

- A line plot shows nothing of it. A marker plot piles its markers at
  `t₀`. A plot of step length against time shows the ramp, which informs
  on a log axis.
- Linear interpolation is unaffected. Two boundaries' clocks are always
  distinct and ordered (§10.5, D-450).
- Finite differences on the log lose digits across a sliver. Across a
  step of `1e-10` s, a state near `1e3` that changes at unit rate loses
  about three.
- A statistic over samples, not over time, counts the start too often.
- Global splines were not checked. Interval ratios of `1e9` may upset
  some end conditions.
- The last three are not new. An adaptive log is uneven, and a `t*`
  boundary can already land one ulp after its step's start.

**The coupling to `h_min`.** A safety floor doubles as the first step.
`h_min` is already no free margin, though. The clock must resolve the
floor, so a run from `t₀ = 0` reaches at most `2⁴⁹·h_min` (§10.5). A floor
of `1e-10` s caps the run near 15.6 hours of simulated time, and one of
`1e-12` s near 9 minutes. The shape adds a second, cheaper consequence to
a parameter that already has one.

**How it reads to a user who knows the field.** The mainstream
Runge–Kutta codes estimate the first step, and most take it as an option.
This is from memory: Hairer's `dopri5`, SciPy and OrdinaryDiffEq use
Hairer's rule, and MATLAB the one-evaluation bound. Hairer's rule falls
back to a fixed `1e-6` when the state or its rate is near zero, so at a
start from rest `dopri5` does what this shape does. The reason for the
shape is specific to the framework: the `Model` shapes a step before the
backend has evaluated anything, and model code in Julia throws. Stated in
two sentences, it reads as a deliberate choice.

## `cbrt` becomes a power

This change rides in this item as its own commit. `BS3` computes its root
as `cbrt(scaled_error)` at two sites of `attempt!`. Both become
`scaled_error^-(1/3)`. The third `cbrt`, of `reltol`, retires with
`_starting_bound`.

- The step controller of the next item is then plain data, with no type
  parameter kept only to preserve bits.
- The spec and D-461 already write the factor as `err^(-1/3)`, so no
  design text changes.
- The difference is in the last bit and means nothing to step control. A
  zero error still gives `Inf`, and the clamp takes it to the growth
  bound.
- Before the first release nobody depends on `BS3`'s bits.
- It lands here because both changes move `BS3`'s figures. Together they
  move the tutorial's quoted figures once.

## The probe's questions

The prototype answers these before the ruling.

- How many steps and rejections the start takes on the tutorial's flight
  (`docs/src/tutorial/linearize.md`, `Δt_frame = 1`, `h_min = 1//1000`),
  and on D-461's Kepler orbit, eccentricity 0.8 at a 2 s frame and a
  tolerance of `1e-6`.
- How many steps the first span takes on a tick-capped model, the example
  closed loop.
- Whether the last step of the ramp overshoots and costs a rejection.
- What a sweep of short runs pays, as a share of each run.
- How a start from trim behaves under a coarse frame with no `h_max`,
  today and under this shape.
- What moves in the suite and the pages. In `test/test_adaptive.jl` the
  checks at lines 235, 257 and 329 pin a clamped value or compare at a
  relative tolerance, so the root's change should leave them. The floor
  start may not. The tutorial quotes 418 steps, 4e-4 m/s and steps
  "growing from 2 ms" under a floor of 1 ms.

## Where the text goes

- **The rule** goes to §10.2. **The alternatives above** go to the log
  entry that rules it, which supersedes part of D-461.
- **What a user sees** goes to one sentence at the `h_min` keyword of
  `Deployment`, which every adaptive method's docstring links to. The
  methods' docstrings say nothing of the start. The draft:

  ```
  - `h_min`: the floor of an adaptive method's steps in seconds, taking the
    values `h_max` takes. A run that `init!` opens takes its first step at the
    floor. A distance to a [mandatory instant](@ref g-mandatory-instant)
    shorter than it is one step. A fixed-step method leaves it unused.
  ```

- **The glossary's entry for the floor** may take the same clause. It
  needs no word on fixed-step methods, since only a proposing method has
  a floor.
- **The tutorial's section on adaptive steps** plots the step lengths, so
  its paragraph takes a clause on the ramp.
- **The user guide** owes a section on offline studies under an adaptive
  method. The list of what it says is in the notes of the next item. Its
  line on the first steps is this item's. The debt joins the guide's
  bullet in `design/pending.md` in the commit that rules this shape, not
  before.

## What stays

`h_max` remains the bound on every step. A model with events still wants
it, since a guard is checked at step ends, and one that goes holding and
back inside a long step is missed.

## Open

- The ruling itself, which waits for the probe. The trade is the user's:
  a slower start in the home domain against a safe first step for the
  offline user.
- Whether the glossary's entry takes the clause.

## Out of scope

- A first-step keyword.
- A regular output grid sampled from the log through the interpolant.
