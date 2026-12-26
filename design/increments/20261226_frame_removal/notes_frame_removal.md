# Removing the frame: the increment's notes

The decisions here come from a design discussion with the user that began on
2026-12-26. The numbers of the table and the checklist are the discussion's,
and they stay fixed as items settle.

## State, 2026-12-26

- In design. Items 4, 6, 11, 17, 20, 21 and 22 are settled, and the loop unit and
  the run's stops with them. Items 5, 7, 9, 12, 13, 16 and 26 are open.
- Not prototyped. Nothing in the spec, the log, `src/` or `test/` has changed.
- The code was read at `eb613bd7`.
- An earlier report, `design/reports/20261223_frame_removal`, was left unread at
  the user's request, so that this analysis stands on its own. It is to be
  compared with these notes before the prototype.

## Why

The frame dates from the time when the integration step was fixed and
predefined. It provides three things today.

1. A ceiling, since no step crosses a frame top. `h_max` provides it already.
2. A coarser grouping of steps for the exchange with the outside.
3. A regular grid that does not depend on the state. Under a fixed-step method
   the schedule and `h_max` provide one too. Under `BS3` only the frame does,
   apart from the due instants.

An element tied to the frame top moves to the end of the loop unit defined
below. An element tied to the frame length moves to that unit where it can, never
to the length of a step, which a `t*` can leave tiny. Pacing and yielding move to
the wall clock.

## The elements tied to the frame

The verdicts are the analysis's proposals. Only the decisions below are the
user's rulings.

| # | Element | New home | Verdict |
|---|---|---|---|
| 1 | Forced step end at a frame top | none, only due instants remain | no steps cut short by the frame grid |
| 2 | Drain of root inputs | the unit's end, never a `t*` | inputs still hold within a step |
| 3 | Stop and pause reads | the unit's end | more responsive |
| 4 | `t_end` check | a stop at `t_end` itself | settled |
| 5 | `step!(frames = n)` | a count | open |
| 6 | `step!` with `t_plus` or `t_to` | a unit's end | settled |
| 7 | Checkpoint, restore, `linearize`'s operating point | the unit's end | open |
| 8 | `StepError`'s pointer and `t_entry` | the start of the failing unit | less to run again |
| 9 | Trace ordinal | the time of the unit's end | open |
| 10 | `frame` in `Snapshot`, `Series`, `Checkpoint` | none, `boundary` and `t` remain | drop |
| 11 | Diagnostics fold | the unit's end | settled |
| 12 | Pacer deadline | the wall clock | open |
| 13 | Yield with devices attached | the wall clock | open |
| 14 | Table freshness, and the notice after a drain that wrote | the unit's start | one rule for every step after an advance's first |
| 15 | `frame_top!` hook | a hook at the unit's start | same role |
| 16 | `frame!(model, k)` | a call without `k` | open |
| 17 | Default and cap of `h_max` | none, required under a fixed step alone | settled |
| 18 | `Δt_unit = gcd(Δt_frame, Δt_base)` | `Δt_base`, or `h_max` with nothing discrete under a fixed step | simpler |
| 19 | Last frame and clock resolution limit | the last position on that unit | simpler |
| 20 | `localization_tol · Δt_frame` | a fraction of the unit's length, or seconds | settled |
| 21 | `localization_budget` per frame | per loop unit | settled |
| 22 | One `StepFloor` report per frame, one `ChatteringBudget` per event per frame | one per episode | settled |
| 23 | Debt threshold `5·Δt_frame/p` | a wall-clock constant | goes with 12 |
| 24 | Steps-per-frame line and chart row in `show` | dropped or restated | cosmetic |
| 25 | `dt_frame` in the descriptor | dropped | breaks the inspector's format |
| 26 | Instants that no step crosses, as the frame tops are | the run's stops, optional | settled but for the keyword's name |

Row 26 is new. It is the run's stops, which take over the frame's role of setting
instants that no step crosses.

## Checklist

An item is crossed off when the user settles it, and its decision then enters
the next section.

Reports and tolerances:

- [x] **21, `localization_budget`.** Settled, see below.
- [x] **22, the `StepFloor` and `ChatteringBudget` reports.** Settled, see below.
- [x] **11, the diagnostics fold.** Settled, see below.
- [x] **20, `localization_tol`.** Settled, see below.

The model's position:

- [ ] **7, checkpoint, restore and `linearize`.** Which boundaries can a
  checkpoint rest on, and what must it store to resume within a span? Is a run
  stopped at a `t*` still refused? Does a `Checkpoint` carry the run's stops, as
  it carries the origin? Proposed for the stops: yes, so that a restored run goes
  on as the original would.
- [ ] **16, `frame!(model, k)`.** What replaces it, and where does the model
  keep its position once no caller passes `k`?

Advancing and halting:

- [ ] **5, `step!(frames = n)`.** What does it count? A loop unit spans no fixed
  duration under `BS3`.
- [x] **6, `t_plus` and `t_to`.** Settled, see below.
- [x] **4, `t_end`.** Settled, see below.
- [x] **17, whether `h_max` is required.** Settled, see below.
- [ ] **26, the name of the stops' keyword.** "Stop" already means the end of a run
  in `stop!` and the stop requests. Proposed: `land_at`, as in
  `init!(sim, condition; land_at = 0:1:120)`.

The outside:

- [ ] **9, the trace's key.** Proposed: each batch keeps the time of its drain,
  and a replay applies it at the first unit's end at or after that time. The
  identical build matches exactly. An ordinal would fail a what-if replay under
  `BS3`, whose steps change with the model. The trace's frame count, the bound of a
  replay, then becomes a time.
- [ ] **12, the pacer's deadline, with 23.** How far may the loop run ahead of
  the wall clock before it waits, and is that a constant or a keyword? A wait at
  every 1 ms step would fall below the 3 ms margin and spin a core.
- [ ] **13, the yield with devices attached.** At which wall-clock interval?
  D-535 yields every 10 ms without devices.

## Decisions

**The loop unit is bounded.** A loop unit runs from one boundary that is not a
`t*` to the next. The step that opens it fixes its latest end, that step's own
end. After a `t*` inside the unit, no step may pass that end. The unit closes at
the first step end that is not a `t*`. It is therefore never longer than the
step that opened it, nor than `h_max` where one is set. The drain and the control
reads run where a unit ends, never at a `t*`.

- Under a fixed-step method a unit is one step, its remainders included.
- Under a proposing method the controller is still asked for a length after a
  `t*`, as D-460 rules. Only the reach of the next step changes, from the next
  mandatory instant to the unit's end.

```julia
unit_end = t + h                              # set by the step that opens the unit
h = _shaped(model, propose(stepper), t★, unit_end)   # after a t* inside it
```

The reason is a proposing method under frequent events. Its `t*` ends the step
and the next step is shaped afresh, so without the bound a unit may never close.
A relay that switched every 0.6 s kept one unit open for a whole run of 10 s. No
input would have landed and no stop would have been read.

Rejected:

- *A unit with no fixed end.* It is the case above.
- *A drain at a `t*`.* A fixed-step method splits a step there, and the inputs
  must hold across both pieces.

**The run's stops.** A run takes an optional set of instants that no step crosses,
its stops. `init!` takes them, and the `Run` owns them. A step that would cross the
next stop is cut there. The stop is a boundary and closes the unit.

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

Rejected:

- *A stop as a due instant, reached by equal division.* It moves every step from the
  start of the run, and it takes more steps.
- *The stops on the `Deployment`.* It holds periods, and it does not know the origin.
- *The stops on the `Model`.* It can be stepped without a run.
- *A sampler component whose ticks force step ends.* It costs an edit of the model,
  and each tick clears `BS3`'s memory.

**4. A run ends at `t_end` exactly.** `t_end` stays a keyword of the advance, and it
acts as a stop that ends the run. It relies on no `h_max`. Where it cuts a step, the
run adds it to its recorded stops, so a replay that names no end reproduces the last
step.

- A step end within a few ulps of `t_end` counts as `t_end`, so no sliver appears.
- A stopped run is a prefix of the unstopped one but for its last point. §2.4 is
  amended to say so.
- A run ended at `t_end`, restored from its checkpoint and continued no longer
  matches a single run bit for bit where `t_end` cut a step. A fixed-step method
  keeps the later step ends.

**6. `t_plus` and `t_to` halt at a unit's end and never cut a step.** They halt at the
instant asked for where a step ends there, as at a declared stop. So splitting a run
across calls still leaves its trajectory bit-identical (§2.4). The rounding of each
stays as D-561 has it.

**17. `h_max` is required under a fixed-step method and optional under an adaptive
one,** which requires `h_min`, as today. An adaptive run with no `h_max`, no stop
and nothing discrete can take a very long step on an easy problem, and no input lands
until it ends. The user guide says so for paced runs and runs with devices.

Rejected:

- *`h_max` required under every method.* The user does not want it imposed, and
  neither the localization nor the end time needs it.

**21. `localization_budget` counts the `t*` of one loop unit, and the count
resets when the unit closes.** The unit already carries the drain and the control
reads, so the budget takes no window of its own. The count is zero wherever a
unit ends, so a checkpoint that rests there stores nothing for it.

- D-446 rejected a budget per step for two reasons. A `t*` ends its step under a
  proposing method, which would leave such a budget empty, and the unit outlives
  its `t*`. The bound on one frame's localizations would grow with its steps,
  which no longer applies.
- The bound per second of simulated time loosens as steps get shorter. A unit
  under a fixed step costs at most `localization_budget + 1` pieces.
- A model with more events than the budget in one unit still exhausts it, as one
  with more events than the budget in a frame does today. The user sets a shorter
  `h_max` or raises the budget.

Rejected:

- *A moving window of `h_max`.* It needs an `h_max` in every deployment. It adds a
  second notion of exposure beside the unit, and its state would enter the
  checkpoint. It also leaves the unit unbounded, so the relay's inputs would still
  never land.
- *A count of consecutive localized steps, reset by a quiet step.* The relay
  switched 18 times with no quiet step between, so a budget of 8 would condemn
  it. D-446 already rejects it.

**22. `ChatteringBudget`, `StepFloor` and `FiringBudget` report once per
episode.** An episode opens at the first unit with the fault, which files the
report. It lasts through every following unit with the fault, and the first clean
unit ends it.
`ChatteringBudget` keeps an episode per event, whose fault is a crossing that the
spent budget left unlocalized. `FiringBudget` keeps one per event too, whose fault
is a boundary at which the event spent its firing budget. `StepFloor` keeps one for
the model, whose fault is a step taken at the floor. The report gives no duration.
The status's cumulative counts then count episodes of these kinds, not
occurrences.

The reason is steady trouble. A unit can be one step long, so a report per unit
would file one at almost every step.

Rejected:

- *One report per unit, as per frame today.* It is the flood above.
- *The episode's duration in the report.* The user needs none, and it would delay
  the report to the episode's end or take a second one.
- *`FiringBudget` left at one report per event per boundary.* It is the loop's
  other warning that repeats under steady trouble. The episode costs the count of
  the boundaries it touched.

**11. The loop takes the diagnostic cells at every unit's end, and the mechanism
stays as it is.** A cell keeps the first 16 values since the last take, then the
first of each kind it lacks, and counts the rest. The cap is per take.

- Under frequent takes the cap limits nothing. A 10 kHz flood kept 720 of 10074
  values in 1 s with a take every 20 ms, and all 9991 with one every 5 µs.
- An unpaced run of a small model already takes that often, since its frame lasts
  a few microseconds.
- A paced run stays protected if item 12 settles as proposed. The loop runs a
  burst of units and waits, and a flood during the wait lands in one take.
- A quiet take costs about 9 ns per cell.

Rejected:

- *A take on a wall-clock timer.* It is a second schedule in the loop, and a
  report could reach the snapshots well after the event it describes.

**20. The localization tolerance is a fraction of the unit's length, or a width in
seconds.** `localization_reltol`, `1e-6` by default, stops the bracket at that
fraction of the length of the unit the crossing lies in. `localization_abstol`
stops it at a width in seconds, and replaces the relative one where it is given. A
deployment that passes both is refused. `localization_tol` retires.

- The step that opens the unit fixes the length, so a `t*` late in it does not
  shrink the scale. That was D-446's reason against the length of the piece being
  localized.
- Under a proposing method the width follows the controller, D-446's other reason.
  It costs no precision that matters, since the integration error is far larger.
  Under `BS3` at its default tolerances the oscillator's first two crossings lie
  0.5 ms and 2.2 ms from a tight reference at every width from 1e-4 s to 1e-9 s.
- A relative bracket takes at most about 21 trials at the default.
- A fixed-step run whose units equal today's frames keeps its trajectory.

Rejected:

- *A fraction of `h_max`.* It needs an `h_max` in every deployment, and it locates
  coarsely under a long bound.
- *An absolute width alone.* No default suits every model, as D-446 says.
- *Both widths at once, the larger one winning,* as an integrator's tolerances
  combine. A user who sets a tight absolute width would see no effect.

## Figures

`probes/unit.jl` redefines `_frame_steps!` in its own session and compares the
unit with and without the fixed end. The method is `BS3` with `h_max = 1` and
the localization budget lifted. One 1000 s frame stands for no frame. The relays
run for 10 s and the oscillator for 60 s.

| Model | Unit | Steps | `t*` | Most `t*` in a unit | Longest unit |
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

| Stop every | Steps, cut | Steps, equal division |
|---|---|---|
| none | 686 | 686 |
| 10 s | 687 | 716 |
| 1 s | 813 | 884 |
| 0.5 s | 931 | 990 |

The first step that differs from the run with no stops is the one a stop cuts, and
under equal division the run's second. OrdinaryDiffEqCore cuts too, by the lesser of
the proposed step and the distance to the `tstop` (`integrator_utils.jl`,
`modify_dt_for_tstops!`).

`probes/fold.jl` measures the quiet take and the flood of item 11, on four
threads.

## What it touches beyond these notes

- `design/increments/20261222_dp5/notes_dp5.md`. Its R8 and R9 rest on the frame
  as the period of supervision.
- D-081, D-132, D-133, D-443, D-445, D-446, D-449, D-460 and D-561, at least.
- §2.4, on what fixes a trajectory, which gains the stops, and on how a run ends.
- The inspector, through the descriptor's `dt_frame`, with a pin bump.
