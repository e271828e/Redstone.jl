# Removing the frame: the increment's notes

The decisions here come from a design discussion with the user that began on
2026-12-26. The numbers of the table and the checklist are the discussion's,
and they stay fixed as items settle.

## State, 2026-12-26

- In design. Items 11, 20, 21 and 22 are settled, and the loop unit with them. The
  rest of the checklist is open, item 17 reopened among it.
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
| 4 | `t_end` check | the unit's end | open |
| 5 | `step!(frames = n)` | a count | open |
| 6 | `step!` with `t_plus` or `t_to` | a unit's end | open |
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
| 17 | Default and cap of `h_max` | none | open, whether `h_max` is required |
| 18 | `Δt_unit = gcd(Δt_frame, Δt_base)` | `Δt_base`, or `h_max` with nothing discrete under a fixed step | simpler, follows 17 |
| 19 | Last frame and clock resolution limit | the last position on that unit | simpler |
| 20 | `localization_tol · Δt_frame` | a fraction of the unit's length, or seconds | settled |
| 21 | `localization_budget` per frame | per loop unit | settled |
| 22 | One `StepFloor` report per frame, one `ChatteringBudget` per event per frame | one per episode | settled |
| 23 | Debt threshold `5·Δt_frame/p` | a wall-clock constant | goes with 12 |
| 24 | Steps-per-frame line and chart row in `show` | dropped or restated | cosmetic |
| 25 | `dt_frame` in the descriptor | dropped | breaks the inspector's format |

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
  stopped at a `t*` still refused?
- [ ] **16, `frame!(model, k)`.** What replaces it, and where does the model
  keep its position once no caller passes `k`?

Advancing and halting:

- [ ] **5, `step!(frames = n)`.** What does it count? A loop unit spans no fixed
  duration under `BS3`.
- [ ] **6, `t_plus` and `t_to`.** At which unit's end do they halt, and is an
  irregular instant acceptable under `BS3`?
- [ ] **4, `t_end`.** How does a run honour its end time? The answer must not rely
  on `h_max` (the user, 2026-12-26). An adaptive step on an easy problem has no
  other limit where nothing discrete is due. With an end at 60 s, a state of
  constant slope took one step of 1e6 s, the whole frame that stood for no frame.
- [ ] **17, whether `h_max` is required.** The user does not want it imposed on
  every deployment. Proposed: a fixed-step method requires `h_max`, and an adaptive
  one requires `h_min`, as today, and takes `h_max` as an option. It goes with
  item 4.

Items 4 to 6 share one decision, whether a sampler answers the need for regular
instants under an adaptive method. A sampler is a discrete component at an
`Absolute` rate, whose ticks force step ends. It costs an edit of the model, and
each tick clears `BS3`'s memory. A halt that forces a step end is weighed against
two rules of §2.4. Splitting a run across calls leaves its trajectory
bit-identical, which bears on `t_plus` and `t_to`, whose run goes on. A stopped
run's trajectory is a prefix of the unstopped one, which bears on `t_end`, whose
run closes.

The outside:

- [ ] **9, the trace's key.** Proposed: each batch keeps the time of its drain,
  and a replay applies it at the first unit's end at or after that time. The
  identical build matches exactly. An ordinal would fail a what-if replay under
  `BS3`, whose steps change with the model.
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

`probes/fold.jl` measures the quiet take and the flood of item 11, on four
threads.

## What it touches beyond these notes

- `design/increments/20261222_dp5/notes_dp5.md`. Its R8 and R9 rest on the frame
  as the period of supervision.
- D-081, D-443, D-445, D-446, D-449, D-460 and D-561, at least.
- The inspector, through the descriptor's `dt_frame`, with a pin bump.
