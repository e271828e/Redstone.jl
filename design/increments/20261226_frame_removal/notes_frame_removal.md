# Removing the frame: the increment's notes

The decisions here come from a design discussion with the user that began on
2026-12-26. The numbers of the table and the checklist are the discussion's,
and they stay fixed as items settle.

## State, 2026-12-26

- In design. Every item of the checklist and every row of the table is settled, with
  the terms step and substep.
- The work is split in four parts, in `design/increments/roadmap_frame_removal.md`.
- Not prototyped. Nothing in the spec, the log, `src/` or `test/` has changed.
- The code was read at `eb613bd7`. `01cc6345` has reworked the run loop and the control
  plane since, so each part checks these notes against the master it starts from.
- No figure here comes from the package's own suite. The probes run or override the loop
  in their own session, on small models.
- An earlier report, `design/reports/20261223_frame_removal/report.md`, was left unread
  until every item was settled. "Against the earlier report" below compares the two.

## Why

The frame dates from the time when the integration step was fixed and
predefined. It provides three things today.

1. A ceiling, since no integration step crosses a frame top. `h_max` provides it
   already.
2. A coarser grouping of integration steps for the exchange with the outside.
3. A regular grid that does not depend on the state. Under a fixed-step method
   the schedule and `h_max` provide one too. Under `BS3` only the frame does,
   apart from the due instants.

An element tied to the frame top moves to the end of the step, as defined below.
An element tied to the frame length moves to the step's length where it can, never
to a substep's, which a `t*` can leave tiny. Pacing and yielding move to the wall
clock.

## The elements tied to the frame

Every row is settled with the user. "Decisions" below holds the rulings.

| # | Element | New home | Verdict |
|---|---|---|---|
| 1 | Forced step end at a frame top | none, only due instants remain | settled |
| 2 | Drain of root inputs | the step's end | settled, under "Step and substep" |
| 3 | Stop and pause reads | the step's end | settled, under "Step and substep" |
| 4 | `t_end` check | a stop at `t_end` itself | settled |
| 5 | `step!(frames = n)` | `step!(steps = n)` | settled |
| 6 | `step!` with `t_plus` or `t_to` | a step's end | settled |
| 7 | Checkpoint, restore, `linearize`'s operating point | wherever a run stops, a `t*` included | settled |
| 8 | `StepError`'s pointer and `t_entry` | the start of the failing step | settled |
| 9 | Trace ordinal | the time of the drain | settled |
| 10 | `frame` in `Snapshot`, `Series`, `Checkpoint` | none, `boundary` and `t` remain | settled |
| 11 | Diagnostics fold | the step's end | settled |
| 12 | Pacer deadline | the wall clock | settled |
| 13 | Yield with devices attached | the wall clock | settled |
| 14 | Table freshness, and the notice after a drain that wrote | the step's start | settled |
| 15 | `frame_top!` hook | `step_start!`, at the step's start | settled, under 16 |
| 16 | `frame!(model, k)` | `step!(model)` | settled |
| 17 | Default and cap of `h_max` | none, required under every method | settled |
| 18 | `Δt_unit = gcd(Δt_frame, Δt_base)` | `Δt_base`, or `h_max` with nothing discrete under a fixed step | settled |
| 19 | Last frame and clock resolution limit | none, a step the clock cannot resolve is refused | settled |
| 20 | `localization_tol · Δt_frame` | a fraction of the step's length, or seconds | settled |
| 21 | `localization_budget` per frame | per step | settled |
| 22 | One `StepFloor` report per frame, one `ChatteringBudget` per event per frame | one per episode | settled |
| 23 | Debt threshold `5·Δt_frame/p` | a wall-clock constant | settled |
| 24 | Steps-per-frame line and chart row in `show` | none, both dropped | settled |
| 25 | `dt_frame` in the descriptor | none, with a major bump of the format | settled |
| 26 | Instants that no step crosses, as the frame tops are | the run's stops, `land_at`, optional | settled |
| 27 | Input epochs, the test that tells an edge an input caused from a crossing (§10.4, D-182) | the step's start | follows from 2 |
| 28 | The panel's echo of an edit (§11.7) | the end of the step whose drain took it | follows from 2 |

Row 26 is new. It is the run's stops, which take over the frame's role of setting
instants that no step crosses. Rows 27 and 28 come from the earlier report.

## Checklist

An item is crossed off when the user settles it, and its decision then enters
the next section.

Reports and tolerances:

- [x] **21, `localization_budget`.** Settled, see below.
- [x] **22, the `StepFloor` and `ChatteringBudget` reports.** Settled, see below.
- [x] **11, the diagnostics fold.** Settled, see below.
- [x] **20, `localization_tol`.** Settled, see below.

The model's position:

- [x] **7, checkpoint, restore and `linearize`.** Settled, see below.
- [x] **16, `frame!(model, k)`.** Settled, see below.

Advancing and halting:

- [x] **5, `step!(frames = n)`.** Settled, see below.
- [x] **6, `t_plus` and `t_to`.** Settled, see below.
- [x] **4, `t_end`.** Settled, see below.
- [x] **17, whether `h_max` is required.** Settled, see below.
- [x] **26, the run's stops and their keyword.** Settled, see below.

The outside:

- [x] **9, the trace's key.** Settled, see below.
- [x] **12, the pacer's deadline.** Settled, see below.
- [x] **13, the yield with devices attached.** Settled, see below.
- [x] **23, the debt threshold.** Settled, see below.

## Decisions

**Step and substep.** A step is one pass of the loop, a drain and the stretch it
integrates, and it runs from one boundary that is not a `t*` to the next. A substep
is what the integrator advances in one accepted attempt. A step is one substep
unless a localized event divides it.

```
step:       |----------------------|-----------|
substep:    |--------|-------------|-----------|
                     t*
```

- A `t*` ends a substep and never a step. The drain, the control reads and the take
  of the diagnostic cells therefore run at every step's end, with no exception for a
  `t*`.
- Without localized events the two coincide, so most users meet one word.
- "Substep" is unused in the spec, `src/` and `docs/` today. The spec's "step" often
  means the substep, in §10.2 and §10.4 above all. D-460's "a `t*` ends its step"
  becomes "ends its substep".

Rejected:

- *"Step" for the integrator's piece, and another word for the pass, such as
  "cycle".* `steps = 10` would then count something the docs do not call a step, and
  "cycle" already names an algebraic loop.

**The step is bounded.** The substep that opens a step fixes the step's latest end,
that substep's own end. After a `t*`, no substep may pass that end. The step closes at
the first substep's end that is not a `t*`. It is therefore never longer than the
substep that opened it, nor than `h_max`.

- Under a fixed-step method a step is one planned length, cut into substeps by its
  `t*` alone.
- Under a proposing method the controller is still asked for a length after a
  `t*`, as D-460 rules. Only the reach of the next substep changes, from the next
  mandatory instant to the step's end.

```julia
step_end = t + h                              # set by the substep that opens the step
h = _shaped(model, propose(stepper), t★, step_end)   # after a t* inside it
```

The reason is a proposing method under frequent events. Its `t*` ends the substep
and the next one is shaped afresh, so without the bound a step may never close. A
relay that switched every 0.6 s kept one step open for a whole run of 10 s. No input
would have landed and no stop would have been read.

Rejected:

- *A step with no fixed end.* It is the case above.
- *A drain at a `t*`.* A fixed-step method splits its planned length there, and the
  inputs must hold across both pieces.

**26. The run's stops.** A run takes an optional set of instants that no step
crosses, its stops, as in `init!(sim, condition; land_at = 0:1:120)`. The `Run` owns
them. A substep that would cross the next stop is cut there. The stop is a boundary
and ends the step. The keyword avoids "stop", which `stop!` and the stop requests use
for the end of a run.

```julia
target = proposal === nothing ?
    instant(span, i) :                 # fixed: the i-th end, from its index
    t + shaped(proposal, t, limit)     # proposing: from the clock
t_end = min(target, stop)
clock.t == target && (i += 1)          # the index moves once its end is reached
```

- The shaping rule never sees a stop, so nothing before the first stop moves. Equal
  division holds toward the due instants alone.
- The step after a stop needs no rule of its own. A fixed-step method takes its
  ends from an index, so it finishes the step that was cut, and every later end
  stays in place. A proposing method is asked again from the stop.
- The loop passes the model the next stop alone. The model never holds the set.
- The stops move the trajectory, and the `Run` still owns them, as the origin does.
  Both are instants on one run's clock, recorded in the trace and restored by a
  replay, never compared. D-443 kept the frame off the `Simulation` because a replay
  could accept another one, which the recording rules out here.
- A set such as `0:1:120` gives regular instants under an adaptive method, so
  results compare at common times.
- **A stop is passed once the clock is within 4 ulps of it or beyond it.** The loop cuts
  a step only at a stop not yet passed, and only where the step's end lies more than 4
  ulps past it. The end keeps its own clock, since a tick and a fixed step's end must
  not move. Stops that nearly coincide therefore merge, the last one and `t_end`
  included, and a stop at or before the origin is passed and never refused.
- Such stops come from rounding. `k * 0.1` misses the clock of a tick at `k//10` by an
  ulp at 432 of the first 1200, and each miss would take a step of one ulp more.
- A wider gap is real and gets its step. A sum such as `t += 0.1` drifts by hundreds of
  ulps, which no width tells from a real gap. The docstring of `land_at` recommends a
  range.
- The ulp is that of the larger of the clock and the origin, as in `_frame_slack`. The
  4 came in with `15135ba7`, which gives no reason beyond "a few ulps". It holds twice
  the worst miss measured, 2 ulps, over six ways to write `t₀ + k·Δt`. The loop, the
  halts of item 6 and the shaping rule read it from one definition.

Rejected:

- *A stop as a due instant, reached by equal division.* It moves every step from the
  start of the run, and it takes more steps.
- *Every stop taken as written.* `BS3` then takes 3305 steps for 1362 under stops at
  `k * 0.1`, since a tiny step makes its controller propose tiny ones.
- *A stop before the origin refused.* A restore passes stops by, so a set would be legal
  at one door and not at the other.
- *The stops on the `Deployment`.* It holds periods, and it does not know the origin.
- *The stops on the `Model`.* It can be stepped without a run.
- *A sampler component whose ticks force step ends.* It costs an edit of the model,
  and each tick clears `BS3`'s memory.

**4. A run ends at `t_end` exactly.** `t_end` stays a keyword of the advance, and it
acts as a stop that ends the run. It relies on no `h_max`. The trace records it, as
item 9 says, so a replay that names no end reproduces the last step.

- A step's end within 4 ulps of `t_end` counts as `t_end`, as item 26 says of a stop, so
  no sliver appears.
- A stopped run is a prefix of the unstopped one but for its last point. §2.4 is
  amended to say so.
- A run ended at `t_end`, restored from its checkpoint and continued no longer
  matches a single run bit for bit where `t_end` cut a step. A fixed-step method
  keeps the later step ends.

**5. `step!(sim; steps = n)` advances `n` steps and returns the count advanced,** one
by default. A step that a `t*` divides counts once, and one that a stop cuts counts as
two. Under an adaptive method a count spans no fixed duration.

**6. `t_plus` and `t_until` halt at the first step's end that reaches their instant,
and they never cut a step.** `t_until` replaces today's `t_to`. The call takes steps
until the clock reaches the instant, so it halts there exactly where a step ends there,
as at a declared stop or at an error's `t_entry`. An end within 4 ulps of the instant
reaches it, as item 26 says of a stop, or `t_until = 3 * 0.1` would pass over a tick at
0.3. Splitting a run across calls still
leaves its trajectory bit-identical (§2.4). `land_at` replaces neither, since a stop
never returns control to the caller, and its instants are fixed before the run.

| Keyword | Value | Halts at |
|---|---|---|
| `steps = n` | a count | the end of the `n`-th step |
| `t_plus = Δ` | a duration from the clock | the first step's end that covers it |
| `t_until = t` | an instant | the first step's end at or after it |

D-561 rounds `t_to` down, so that a halt before an event stands before it. An adaptive
method learns where a step ends only by taking it, so that rounding cannot be kept. A
caller who must stand before an event asks for an earlier instant or declares a stop.

Rejected:

- *The last step's end at or before the instant,* under the name `t_upto`. It takes one
  of the three devices below.
- *A step undone where it passed the instant.* Its drain has run, and its events may have
  fired and published.
- *A halt where the proposal would pass the instant.* The attempt may be rejected and end
  before it, so the call halts a step early, and an error no longer reproduces.
- *A step cut at the instant, as at `t_end`.* It moves the trajectory, so an error may not
  reproduce.

**7. A checkpoint rests wherever a run stops, and it stores no position.** The next
due instant, the step's index in its span and the next stop are each the first one
after the clock, so a restore recovers them from the clock. A stop request honoured at
a `t*` ends the step there, so a run stopped at a `t*` can be checkpointed, restored
and linearized. `CheckpointMidFrame` retires, with the checks for a clock off the
frame tops.

- The clocks of two steps' ends never tie or swap (item 19), so comparing clocks is
  exact.
- Under an adaptive method the clock and the stepper's carried state suffice, as
  today.
- A run restored at a `t*` opens a new step there, with its drain. Under an adaptive
  method it can then take other substeps than a run that ignored the request, whose
  step's end still bound it. A fixed-step method keeps its planned ends.
- D-274 refused the checkpoint at a `t*` because the loop integrated whole frames and
  no use was known. The state at a touchdown or a crash is the use.
- The stops travel with the run:

| Call | Stops |
|---|---|
| `init!(sim, condition; land_at)` | the keyword's, none by default |
| `restore!(sim, checkpoint; land_at)` | the checkpoint's, unless the keyword replaces them |
| `restore!(sim, model_state; land_at)` | the keyword's, since a bare state has no run |
| `overlay!(sim, condition)` | the run's own |
| `replay!(sim, trace)` | the recording's, with no keyword |

Rejected:

- *The position in the checkpoint, as a tick and an index.* It restates the clock.

**16. `step!(model, hooks = NoHooks(); land_at = Inf)` replaces `frame!`, and the
model stores its position.** It advances one step and returns whether the hook asked
to end the run. `land_at` is one instant here, the next that no step may cross. The
simulation passes the lesser of the run's next stop and `t_end`. A claimed model
refuses the call.

The position is where the clock stands in the schedule. Under a fixed-step method it
is the span between two due instants, its count of equal steps and the index of the
next one. Under an adaptive method it is the next due instant alone. `init!` and
`restore!` recover it from the clock and each step advances it. Nothing else sets the
clock from outside, so nothing else can leave it stale. A failed step leaves the model
not consistent until one of the two runs.

- `FrameHooks` becomes `StepHooks`, `frame_top!` becomes `step_start!` and
  `integrate_step!` becomes `integrate_substep!`. `settled!` stands, at every
  boundary.
- `StepError` loses its frame index. `t_entry`, the start of the failing step, is the
  whole pointer. `step!(sim; t_until = err.t_entry)` and one more `step!` reproduce it.

Rejected:

- *The position recovered from the clock at every step.* It takes 40 ns with one
  discrete component and 73 ns with sixteen, where today's lookup of the next due
  instant takes 1.8 ns and 14 ns. A two-state model's whole frame takes 134 ns.
- *The position held by the caller.* It is `k` again.

**17. `h_max` is required under every method.** An adaptive one requires `h_min` too, as
today. The user gives `h_max` where they give `Δt_frame` today, so the burden is the same.

- It closes two gaps. `BS3` proposes an infinite first step, which `h_max` caps. And a
  run at rest has no error to hold its step down. With no bound, a paced one computes a
  very long step at once and then waits for the clock, reading no input and no `stop!`.
- The user guide says how to choose it for paced runs and runs with devices, since no
  input lands until a step ends.
- An optional `h_max` under an adaptive method is speculative and not planned. It would
  take an estimate of the first step, a finite length for that estimate at rest, where
  the prototyped one takes the longest step allowed, and a refusal by `run!` and `pace!`
  of a finite pace where nothing bounds the step. Relaxing a required keyword breaks no
  user, so the question can wait.

Rejected:

- *`h_max` optional under an adaptive method from the start,* the first form of this
  item. It leaves the two gaps open.

**18 and 19. Nothing limits a run in advance, and a step that the clock cannot resolve
is refused.** The step throws where its end would take the clock of its start. The last
frame retires, and with it the refusals of an end time, a duration, a count or an origin
for reaching too far.

```julia
t_next > t || refuse(...)     # the clock cannot resolve this step
```

- A clock known from an index is the float nearest its instant, and rounding to nearest
  never swaps two instants. A tie is the only fault, and one comparison finds it.
- D-450 predicts the fault from the least gap a run may take, `h_min` or half of
  `h_max`. The user does not want the two to do that double duty. `h_min` is an
  emergency floor, and one of 1 ns limits a run to 6.5 days even where every step is
  10 ms.
- The refusal comes during the run. For a realistic model it does not come at all, since
  a day into a run the clock resolves 0.015 ns, and at today's Unix time 0.24 µs.
- The last frame also kept the clock's `Int128` arithmetic and the count of base ticks
  in range. Setting the origin computes instead, once, the last position the integers
  can hold, and each step that advances a position compares it with that. An origin that
  leaves no room is refused at the door. Of four origins tried, the nearest limit lies
  290 000 years away.
- A restore takes the first instant after the clock, so one that ties with the clock
  would be skipped. It makes the same check.
- The unit counts the instants known in advance. It is `Δt_base` with discrete
  components. With none it is `h_max` under a fixed-step method, and an adaptive method
  has no unit, since it reads `h_max` as a bound and never counts by it. The guard above applies only where
  something is counted.

Rejected:

- *A last instant from the least gap, met as a final stop.* It keeps the double duty.
- *The least gap as a keyword with a default, such as 1 µs.* It protects nothing unless
  the deployment refuses every `Δt_base` and `h_min` below it, which ties a third
  parameter to the same two.
- *Checked arithmetic at every step.* A clock costs 33 ns for 2 ns from an origin of 0,
  and 43 ns for 12 ns from one at Unix time.

What it lets go, for the prototype:

- `_last_frame`, `_frames_fit`, `_refuse_frame` and `_max_frame`, and the `max_frame` and
  `reach` of the `Lattice`.
- The refusals built on them, in `t_end`, `step!`'s keywords and the origin.
- `_clock_integers`, and the operators that `_instant` takes for its sake.
- The end of the build's trial binding, which reads `_max_frame`.
- D-450 whole, most of §10.5's "Clock resolution and the last frame", and the tests that
  pin the last frame.

The conversions between times and frames go with `Δt_frame`. The `Lattice` may then hold
too little to stay a type, which the prototype settles.

What stays, since it never served the limit:

- The exact origin and the correctly rounded clock (D-456 to D-458), which make a tick
  read the decimal its user types.
- `h_min` at most half of `h_max`, which comes from the shaping near the floor.
- The checks that a schedule's periods count in an `Int`.

**The shaping rule needs a case for no due instant ahead.** It divides the distance to
the next due instant, and a frame top always gave it one. An adaptive run with nothing
discrete has none. Its step is then the proposal, kept between `h_min` and `h_max`, and
the floor's length is `h_min`. Today's formulas give a step of `NaN` there, and the
floor's test never accepts.

```julia
h     = due_ahead ? divided(proposal, distance) : clamp(proposal, h_min, h_max)
t_end = min(t + h, next_stop)       # `Inf` where there is none
```

- A stop or a finite `t_end` ahead does not change the case, since a stop cuts a step
  and never shapes it (item 26). A run to 10 s would otherwise part from one to 20 s
  almost at its first step.
- After a `t*` the rest of a step is divided toward that step's end, which always exists.

Rejected:

- *A distant instant in place of none.* The rounding shows. Toward one at 1e15 s a
  proposal of 0.1 s gives a step of 0.10000000000000006 s.

**1, 8, 10 and 24. What follows from the rest.**

- **1.** A step ends early at a due instant, a stop or a `t*` alone. Schedules that the
  frame grid lined up with keep their trajectories to the bit, and the others move.
- **8.** `t_entry` is the start of the failing step, before any `t*` inside it, so the
  event replays with the step.
- **10.** `Snapshot`, the log's stamps, `Series`, `StatusSeries` and `Checkpoint` lose
  `frame` and keep `t` and `boundary`. No step count takes its place, since nothing needs
  one. Replay checks the checkpoint it starts from by its time.
- **24.** `show(deployment)` loses the steps per frame and the chart's row of frame tops.
  Its chart is then `show(::Schedule)`'s, one column per base tick over one hyperperiod,
  so the two share one function. It amends D-471. A count of steps between ticks is not
  added, since it differs from one span to the next and `h_max` is printed.

**14. The rules on the table and on the notice move from the frame to the step.** The
first stage of a substep reuses the table that the last boundary settled, unless the
step's start says otherwise.

| Before the substep | Table | Notice |
|---|---|---|
| a boundary, with nothing drained | reused | none |
| a drain that wrote | swept | raised |
| the start of a call | swept | none |
| a `t*` inside the step | reused | the handler's, already raised |
| a stop that cut the step | reused | none |

- The first step of a call sweeps, since the loop cannot vouch for the table. A restore
  leaves it stale, and so can an internal such as `apply!`. The sweep changes no value.
- That step raises no notice. Every public write between calls raises its own, by the
  drain or by `overlay!`, and a restore raises none on purpose. A call's start is not
  part of the trajectory, and a notice there would move it. `BS3` took 1337 boundaries
  for 1529 with one at each of 600 calls.
- `step_start!` returns whether it wrote, as `frame_top!` does, and `settled!` writes
  nothing.
- A loop over `step!(model)` sweeps at every step, where it did at every frame. That
  costs 5% to 7% on oscillators, and at most a quarter under `RK4` and a half under
  `Heun`, with one sweep per boundary.

Rejected:

- *A keyword by which the caller of `step!(model)` vouches for the table.* A wrong claim
  gives wrong values in silence, and `step!(sim; steps = n)` reuses the table already.

**21. `localization_budget` counts the `t*` of one step, and the count resets when
the step closes.** The step already carries the drain and the control reads, so the
budget takes no window of its own. The count is zero wherever a step ends, so a
checkpoint that rests there stores nothing for it.

- D-446 rejected a budget per integration step, today's substep, for two reasons. A
  `t*` ends the substep under a proposing method, which would leave such a budget
  empty, and the step outlives its `t*`. The bound on one frame's localizations would
  grow with its integration steps, which no longer applies.
- The bound per second of simulated time loosens as steps get shorter. Under a
  fixed-step method a step takes at most `localization_budget + 1` substeps.
- A model with more events than the budget in one step still exhausts it, as one
  with more events than the budget in a frame does today. The user sets a shorter
  `h_max` or raises the budget.

Rejected:

- *A moving window of `h_max`.* It adds a
  second notion of exposure beside the step, and its state would enter the
  checkpoint. It also leaves the step unbounded, so the relay's inputs would still
  never land.
- *A count of consecutive localized substeps, reset by a quiet one.* The relay
  switched 18 times with no quiet substep between, so a budget of 8 would condemn
  it. D-446 already rejects it.

**22. `ChatteringBudget`, `StepFloor` and `FiringBudget` report once per
episode.** An episode opens at the first step with the fault, which files the report.
It lasts through every following step with the fault, and the first clean step ends
it. `ChatteringBudget` keeps an episode per event, whose fault is a crossing that the
spent budget left unlocalized. `FiringBudget` keeps one per event too, whose fault
is a boundary at which the event spent its firing budget. `StepFloor` keeps one for
the model, whose fault is a substep taken at the floor. The report gives no duration.
The status's cumulative counts then count episodes of these kinds, not
occurrences. `StepFloor` keeps its name, although the floor is a substep's, since a user
without localized events never meets that word.

The reason is steady trouble. A report per step would repeat at every step while it
lasts.

Rejected:

- *One report per step, as per frame today.* It is the flood above.
- *The episode's duration in the report.* The user needs none, and it would delay
  the report to the episode's end or take a second one.
- *`FiringBudget` left at one report per event per boundary.* It too
  repeats under steady trouble. `DebtReanchor` does as well, and item 23 says why it
  takes no episode. The episode costs the count of
  the boundaries it touched.

**9. The trace is keyed by time.** Each batch keeps the clock of its drain, the start
of a step. A replay applies, at each step's start, every record whose time has been
reached, in order. It halts after the step that starts at the last recorded drain.
The trace also records each advance's `t_end` with the clock at which that advance
began, one entry where it differs from the last, and a replay applies it from that
clock on.

- The identical build takes the same steps, so every record matches exactly.
- A modified model under a fixed-step method matches too, since its steps do not
  depend on the state. Under an adaptive method a batch lands less than one step late.
- The clock beside `t_end` keeps the replay bit-identical under an adaptive method. An
  attempt that crossed the end time before it was declared ran whole and was rejected.
  Cut in the replay, it would fail with another length and lead to another retry. On
  the oscillator the two runs parted one step before the end, and such end times
  covered 2.9% of the run.
- The declared stops need no such clock, since they hold from the run's first step.
- `ReplayDiscardedStaging` keeps its name and gives the time of the drain in place of the
  frame.

Rejected:

- *A count of steps as the key.* A what-if under an adaptive method takes other steps,
  so a count falls at another time.
- *`t_end` recorded as one more stop.* It is the case above.

**11. The loop takes the diagnostic cells at every step's end, and the mechanism
stays as it is.** A cell keeps the first 16 values since the last take, then the
first of each kind it lacks, and counts the rest. The cap is per take.

- Under frequent takes the cap limits nothing. A 10 kHz flood kept 720 of 10074
  values in 1 s with a take every 20 ms, and all 9991 with one every 5 µs.
- An unpaced run of a small model already takes that often, since its frame lasts
  a few microseconds.
- A paced run stays protected under item 12. The loop runs a
  burst of steps and waits, and a flood during the wait lands in one take.
- A quiet take costs about 9 ns per cell.

Rejected:

- *A take on a wall-clock timer.* It is a second schedule in the loop, and a
  report could reach the snapshots well after the event it describes.

**20. The localization tolerance is a fraction of the step's length, or a width in
seconds.** `localization_reltol`, `1e-6` by default, stops the bracket at that
fraction of the length of the step the crossing lies in. `localization_abstol`
stops it at a width in seconds, and replaces the relative one where it is given. A
deployment that passes both is refused. `localization_tol` retires.

- The substep that opens the step fixes the length, so a `t*` late in it does not
  shrink the scale. That was D-446's reason against the length of the piece being
  localized.
- Under a proposing method the width follows the controller, D-446's other reason.
  It costs no precision that matters, since the integration error is far larger.
  Under `BS3` at its default tolerances the oscillator's first two crossings lie
  0.5 ms and 2.2 ms from a tight reference at every width from 1e-4 s to 1e-9 s.
- A relative bracket takes at most about 21 trials at the default.
- A fixed-step run whose steps equal today's frames keeps its trajectory.

Rejected:

- *A fraction of `h_max`.* It locates coarsely under a long bound.
- *An absolute width alone.* No default suits every model, as D-446 says.
- *Both widths at once, the larger one winning,* as an integrator's tolerances
  combine. A user who sets a tight absolute width would see no effect.

**12. A paced run computes its steps in bursts, and `lead` sets a burst's length.** At
a step's start the loop waits for that step's deadline once `lead` has passed on the
schedule since the burst opened. A burst opens at the deadline last waited for or last
missed, and at an anchor. `lead` is a keyword beside `margin`, in seconds of wall time,
10 ms by default. It has no live setter.

```julia
deadline - mark >= lead || return     # the burst goes on, with a slack for rounding
```

- The loop waits every `lead`, rounded up to whole steps. That is the longest an input
  can sit unread, the role `Δt_frame` has today. `lead = 0` waits at every step.
- The rule compares deadlines alone, so the time a step takes to compute does not enter.
- A wait costs about 1 ms of a core, most of it the spin of `margin`. Steps of 1 ms
  with a wait at each take a whole core.
- The trajectory does not depend on `lead`, except through when the inputs land.

**In a hardware-in-the-loop run the time between waits, `L`, sets the phase error.** A
burst publishes its outputs early and holds its inputs, so the delay round the loop
differs from the real one by up to about `L/2`, in either direction. That is a phase of
`ω · L/2` at the crossover frequency `ω`, 2.9° at 10 rad/s with 10 ms. An error that
flatters the controller is the worse one. An interface that holds each output until its
own time turns the error into a loss of about `L/2`. A controller that samples faster
than `L` sees the plant stand still and then jump. Such a run sets `lead = 0` and sizes
its step for the loop's bandwidth. The spec states what `lead` bounds, in §10.7. The
advice goes to the user guide, whose bullet in `pending.md` owes it.

Rejected:

- *A wait where the loop is more than `lead` ahead of the wall clock,* this item's first
  form. The time spent computing makes a step of `lead` fall just short, so the loop
  waits every second step and an input can be `2·lead` old. A test that admits equality
  does the same.
- *A wait at every step.* Steps of 1 ms take 98% of a core.

**13. With devices attached, the loop yields at the first step's start 1 ms of wall time
after its last yield.** Without devices the interval stays at the 10 ms of D-535. Both
are constants. A yield costs about 12 µs, and a small model's step can take less than
one, so a yield at every step would dominate the run. At 1 ms it takes about 1.2%. A
step that takes longer than 1 ms still yields each time.

Rejected:

- *A yield at every step,* as at every frame today. It is the cost above.

**23. Debt past 100 ms of wall time is forgiven.** The constant replaces `5·Δt_frame/p`,
and equals it for 20 ms frames at pace 1. A single late step of about a second is
forgiven, where today it can be repaid.

- A run whose stalls exceed 100 ms falls behind for good, even where it could catch up,
  as with a controller that takes 250 ms once a second. Frames of 20 ms do that today.
- `DebtReanchor` repeats under steady trouble and takes no episode, unlike the warnings
  of item 22. The debt grows no faster than the wall clock, so the constant allows at
  most ten a second, and each names time that was lost.
- `overruns` counts the steps at which the debt grew, as it counts frames today.

**25. The descriptor's format goes to 6.0, and the inspector follows at once.** The
deployment's body loses `dt_frame`. `localization_tol` goes too, for
`localization_reltol` or `localization_abstol`, whichever the deployment holds (item 20).

- The inspector follows at once, as its rule on the pin says. Its change is built on a
  branch of its own repository against the local branch here, once the format is final.
  Both are reported together, so one clearance covers both pushes. Redstone goes first,
  and the inspector is then pinned to that commit and released.
- The update takes out the steps per frame, the chart's frame lines and the joint period
  of the timing tab, and it shows the new tolerances in the events tab, where the old one
  reads as a fraction of `Δt_frame`. The help, the fixtures and the tests follow.

Rejected:

- *One update of the inspector for this increment and the first-step estimate.* It rested
  on an `h_max` made optional there, which is not planned.

## Against the earlier report

`design/reports/20261223_frame_removal/report.md` reached nearly the same design on its
own. It reads the tolerance and the budget against the step in which a crossing is first
found, cuts the last step at `t_end`, moves the outside to the step's end, and limits
`StepFloor` as item 22 does. Three things differ or add.

- *Exact instants on the `Deployment`, shaped toward.* The report held that a cut may only
  end a run, since a cut step and its rest give another state than the whole step, and a
  run split into calls would differ. `land_at` is fixed for the whole run, so splitting
  calls moves nothing. Item 26 stands.
- *A crossing past the window's end.* The report's window outlives a later step that
  passes it. The bounded step leaves no such case.
- *The loop's work per step.* The control reads, the drain, the interrupt mask and the
  hosted `try` run once a frame today. Once a step they add 80 to 90 ns to a step that a
  frame divides, 29% with one oscillator and 4% with a hundred. A deployment that sets
  `Δt_frame` alone pays it already. It is accepted, and `probes/loop_overhead.jl` measures
  it.

The report leaves for later a budget per event, since one chattering event spends the
whole budget, and a sampling of the guards inside a step. Both stay out of scope here.

## Found on the way: what a shortened step teaches the controller

The loop shortens a proposed step to meet a due instant, a stop or `h_max`. The
rejection of a shortened step is about the tolerance, as any other. Its acceptance
misleads `BS3`'s controller, which sets its next proposal from the length tried, at
most ten times it, and keeps the small error as its memory. **Ruled: an accepted
shortened step leaves the controller as if the proposed step had been taken.** The
controller scales the error to the proposed length by the method's order and then
updates from that length.

```julia
error *= (proposal / h)^3      # BS3's estimate grows as h³
h = proposal
```

Below a tenth of the proposal the probe leaves the controller alone. That limit is a
choice left to the prototype. `probes/cut_control.jl` ran the oscillator for 60 s:

| Shortened by | Steps, today | Steps, ignored | Steps, scaled |
|---|---|---|---|
| nothing | 662 | 16964 | 662 |
| stops every 1 s | 787 | 16982 | 693 |
| stops every 0.1 s | 1598 | 2308 | 916 |
| ticks every 0.1 s, equal division | 1529 | 2309 | 912 |

*Ignored* leaves the controller unchanged after an accepted shortened step. Equal
division shortens nearly every step a little, so the controller then never updates.
OrdinaryDiffEqCore restores the length it had before the cut and does not scale the
error (`integrator_utils.jl`, `_loopfooter!`).

The item stands on its own in `pending.md`, since ticks shorten steps today. It amends
D-461.

## Figures

`probes/unit.jl` redefines `_frame_steps!` in its own session and compares the step
with and without the fixed end. It calls a step a unit, the discussion's first name
for it. The method is `BS3` with `h_max = 1` and
the localization budget lifted. One 1000 s frame stands for no frame. The relays
run for 10 s and the oscillator for 60 s.

| Model | Step | Substeps | `t*` | Most `t*` in a step | Longest step |
|---|---|---|---|---|---|
| Relay, every 0.6 s | no fixed end | 18 | 18 | 18 | 10.5 s |
| | bounded | 28 | 18 | 2 | 1.0 s |
| Relay, every 0.1 s | no fixed end | 101 | 101 | 101 | 10.05 s |
| | bounded | 118 | 100 | 10 | 1.0 s |
| Relay, every 0.02 s | no fixed end | 501 | 501 | 501 | 10.01 s |
| | bounded | 597 | 501 | 50 | 1.0 s |
| Oscillator, 8 events | no fixed end | 662 | 8 | 1 | 0.192 s |
| | bounded | 686 | 8 | 1 | 0.192 s |

`probes/frameless.jl` compares today's runs, `Δt_frame = h` with no bound,
against one 1000 s frame with `h_max = h` and the tolerance rescaled to match.
The model is an oscillator with a localized event and a discrete controller,
under `RK4` for 6 s.

| Tick period | `h` | Boundaries, today and without frames | Result |
|---|---|---|---|
| 0.1 s | 0.05 s | 122, 122 | bit-identical |
| 0.05 s | 0.1 s | 122, 122 | bit-identical |
| 0.07 s | 0.1 s | 139, 88 | differs |
| 0.13 s | 0.1 s | 104, 95 | differs |

The two harmonic schedules keep their trajectories, and the others take fewer
steps. Under `BS3` with a 1 s frame the oscillator published at all six whole
seconds of a 6 s run. Without frames it published at none and ended at 6.038 s.

`probes/tolerance.jl` measures the crossings of item 20 against a `BS3` run at
`reltol = 1e-9`, and the adaptive runs with no `h_max` of item 4.

`probes/stops.jl` compares a step cut at a stop with equal division toward it. The
method is `BS3` on the oscillator, over 60 s.

| Stop every | Substeps, cut | Substeps, equal division |
|---|---|---|
| none | 686 | 686 |
| 10 s | 687 | 716 |
| 1 s | 813 | 884 |
| 0.5 s | 931 | 990 |

The first substep that differs from the run with no stops is the one a stop cuts, and
under equal division the run's second. OrdinaryDiffEqCore cuts too, by the lesser of
the proposed step and the distance to the `tstop` (`integrator_utils.jl`,
`modify_dt_for_tstops!`).

`probes/near_stops.jl` declares stops beside ticks every 0.1 s, over 60 s. Under the 4
ulps the first two rows end in the same state to the bit as the run with no stops.

| Stops | `RK4`, as written | `RK4`, 4 ulps | `BS3`, as written | `BS3`, 4 ulps |
|---|---|---|---|---|
| none, or `k / 10` | 609 | 609 | 1362 | 1362 |
| `k * 0.1` | 826 | 609 | 3305 | 1362 |
| `t += 0.1` | 1194 | 1131 | 6437 | 5879 |

`probes/instant_rounding.jl` measures the misses of item 26, over 13 periods, 7 origins
and 3000 instants each.

`probes/position.jl` recovers a fixed-step run's position from its clock, for three
schedules from three origins, one of them a wall-clock time. All 1 986 312 positions
came back right, half of them inside a step.

`probes/position_cost.jl` measures the lookup and the recovery of item 16, unoptimized.

`probes/end_time.jl` prints the attempts around an end time declared late, for item 9.

`probes/pacing.jl` runs a small model for 3 s at pace 1 on one thread, with no device,
for items 12 and 23. Today's rule is the first row, and each run is one sample.

| Steps | Rule | CPU | Waits | Farthest ahead |
|---|---|---|---|---|
| 1 ms, in a 20 ms frame | a wait at every frame top | 4.9% | 149 | 20 ms |
| 1 ms | a wait at every step | 98.3% | 2975 | 1 ms |
| 1 ms | `lead` of 5 ms | 23.8% | 492 | 6 ms |
| 1 ms | `lead` of 10 ms | 9.7% | 272 | 11 ms |
| 1 ms | `lead` of 20 ms | 4.9% | 142 | 21 ms |
| 20 ms | `lead` of 10 ms | 5.7% | 149 | 20 ms |
| 20 ms | `lead` of 20 ms | 2.5% | 74 | 40 ms |

These runs shared the machine with other work. The largest lateness of some reached 8 ms
and is unexplained, so part 2 measures again on a quiet machine and with a device. Its
`lead` is item 12's first form, measured against the wall clock. The cost of a
yield is D-535's figure and was not measured again.

`probes/pacing_schedule.jl` compares that form with the settled one, for a `lead` of
10 ms. Each run is one sample of 2 s, with no device.

| Steps | Waits, by the clock | Farthest ahead | Waits, by the schedule | Farthest ahead |
|---|---|---|---|---|
| 1 ms | 181 | 11 ms | 199 | 10 ms |
| 3 ms | 166 | 12 ms | 166 | 12 ms |
| 5 ms | 133 | 15 ms | 199 | 10 ms |
| 10 ms | 99 | 20 ms | 199 | 10 ms |
| 20 ms | 99 | 20 ms | 99 | 20 ms |

The settled form takes 5% to 11% of a core.

`probes/pacing_overload.jl` runs today's pacer with a controller too slow for its pace,
for item 23. A tick of 150 ms every 0.1 s gave 29 `DebtReanchor` in 6.9 s.

`probes/hil_delay.py` computes the delay round a hardware-in-the-loop run, for item 12.
It is a timing model and not a Redstone run. The controller answers the newest snapshot
of each burst.

| Time between waits | Controller takes 3 ms | Controller takes 12 ms |
|---|---|---|
| 1 ms | 2.1 ms | 11.1 ms |
| 5 ms | 2.1 ms | 12.1 ms |
| 10 ms | 4.6 ms | 14.6 ms |
| 20 ms | 9.6 ms | 9.6 ms |

`probes/at_rest.jl` runs a model at rest under `BS3` with nothing to bound its step, for
item 17. It crossed a frame of 1e8 s in one step. In a paced run of 5 s steps, a `stop!`
at 1 s ended the run at 5 s.

`probes/clock_integers.jl` measures the arithmetic of items 18 and 19, and
`probes/nothing_ahead.jl` runs today's shaping rule toward an infinite distance. The
origin's clock came out the same under three units.

`probes/freshness.jl` times a step of item 14 with its table reused and swept again.

| Method | Oscillators | Reused | Swept again |
|---|---|---|---|
| `RK4` | 1 | 160 ns | 169 ns |
| `RK4` | 20 | 486 ns | 510 ns |
| `Heun` | 1 | 114 ns | 121 ns |
| `Heun` | 20 | 344 ns | 368 ns |

The same probe raises a notice at every step of the `BS3` oscillator, which then takes
540 steps for 662. The accuracy was not compared. `probes/split_notice.jl` raises one at
each call of a split run. As today the split run matches the whole one to the bit.

`probes/fold.jl` measures the quiet take and the flood of item 11, on four
threads.

## What it touches beyond these notes

- `design/increments/20261222_dp5/notes_dp5.md`. Its R8 and R9 rest on the frame
  as the period of supervision.
- D-081, D-132, D-133, D-274, D-441, D-443, D-445, D-446, D-449, D-450, D-460, D-471
  and D-561, at least.
- §2.4, on what fixes a trajectory, which gains the stops, and on how a run ends.
- The inspector, through the descriptor's format, right after (item 25).
