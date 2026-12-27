# Pacing: the increment's notes

Part 2 of `design/increments/roadmap_frame_removal.md`. It lands items 12, 13 and 23 of
`design/increments/20261226_frame_removal/notes_frame_removal.md` with the frame in
place. That file holds the design and its reasons, and this one what the part adds.

## State, 2026-12-27

- Open on the branch `pacing`, from `3e31260e`, the tip of `clock_limit`. The prototype is
  `6db7c0bc` to `767523e7`, and the coordinator has ruled on its choices, below. The timing
  runs are done, under "Figures", and the prototyper's 21 mutants are all caught. The cold
  review is done on `b749b364`, with the gate passed under both sets of flags, and its
  findings are ruled on under "The cold review". Its fixes are `8a8b48f1`.
- **The user agreed on 2026-12-27 to a turn for the devices in every wait,** decision 9.
- The spec and the log carry the increment as D-573, bursts, D-574, the debt, and D-575, the
  yields. The closing check is done, and the last gate is left.
- The user settled the opening, and agreed that the branch starts ahead of part 1's
  clearance and push. Part 1 lands first, and a change that its clearance brings is merged
  into this branch.
- The roadmap and the `pending.md` bullet are updated on this branch and not on master, whose
  move would cost part 1 a merge and a second gate.

## Decisions of the opening

From the three items:

1. **`run!` takes `lead`,** seconds of wall time, 0.01 by default, with no live setter. At a
   frame top the loop waits for the deadline once `lead` has passed on the schedule since
   the burst opened. A burst opens at the deadline last waited for or last missed, and at an
   anchor. `lead = 0` waits at every frame top but the one after an anchor, as today.
2. **With devices attached the loop yields at the first frame top 1 ms of wall time after its
   last yield.** Without them the interval stays at 10 ms.
3. **Debt past 100 ms of wall time is forgiven.** The constant replaces `5·Δt_frame/p`.
4. **`DebtReanchor` stays one report per forgiveness, and `overruns` counts as today.**

Added at the opening:

5. **With devices attached, the first frame top of an advance yields.** Item 13 counts from
   the last yield, and a loop that starts has none. Without this, an unpaced run shorter
   than 1 ms on one thread ends before any device's `loop` has had a turn.
6. **`lead` is a finite real ≥ 0,** and anything else is refused as `ArgumentInvalid`. `Inf`
   would never wait, which is what `pace = Inf` says already.
7. **The snapshot's pacer record does not carry `lead`, and no reader returns it.** It lives
   in the `Pacer`, which one `run!` owns (D-269).
8. **The slack for rounding is a thousandth of `lead`.** It needs no constant of its own, and
   it vanishes at `lead = 0`, where every deadline passes the test.

Added after the cold review:

9. **With devices attached, every wait gives them a turn,** by its `sleep`, or by one yield
   where the wait is all spin. That yield does not restart the interval of decision 2, and
   nothing changes without devices. The reason and the figures are under "The turn in every
   wait".

## Consequences to write into the docs

- By default a paced run with frames under 10 ms no longer waits at each. An input or a
  control change can then sit for `lead` rounded up to whole frames, and a device that waits
  on snapshots can miss some of those between two waits.
- A paced run ends up to one burst ahead of the wall clock, where today it is one frame. A
  run shorter than `lead` on the wall clock never waits.
- `lead` is in wall time, so at pace `p` a burst spans `lead · p` of simulated time.
- With devices, the loop holds its thread for up to one frame and the longer of 1 ms and the
  spin of one wait. The spin is at most `margin`, and at most the burst.

## Left to the prototype

- The seam that lets a test give the wall time. The hand-driven pacer tests use budgets of
  20 s so that a stall of the machine changes no count. A threshold of 100 ms takes that
  protection away. The bookkeeping of a deadline is best split from the wait, with the time
  as an argument. Judged by: no pin of debt, overruns or bursts depends on real time.
- Whether the pacer's `sleep` counts as a yield for the interval. Judged by the simpler code,
  since a yield too many costs 12 µs a burst.

## Rulings on the prototype

1. **`book_deadline!` holds the bookkeeping and takes the wall time as an argument.** So do
   `anchor!` and `reanchor!`, and the tests give every time. A clock function held in the
   `Pacer` would be a field for tests alone.
2. **The pacer's `sleep` does not count as a yield.** Counting it would save one yield a
   burst, for a value returned through `wait_deadline!`.
3. **A pace change is handled in `wait_deadline!`,** ahead of the clock's reading, so an
   unpaced frame reads no clock for the pacer.
4. **The yields are pinned by the turns of a sticky task on the loop's thread,** against the
   time elapsed. A yield function that takes the time would have one use.
5. **Decision 5 stands as written, and gives a short run on one thread its device's start
   alone.** The first yield starts the device's `loop`. A device that then waits for a
   snapshot gets its next turn 1 ms later. Under `-t 1` a batch staged as the body starts
   lands in frame 1, and one staged at the first snapshot lands in no frame of an unpaced run
   of 100 frames, where it landed in frame 2 before. A second yield at the second frame top
   would serve that one pattern of device, and `ThreadBudget` already warns of such a run.
6. **A pace change or an un-pause re-anchors where the loop stands, as D-021 rules.** A run
   caught in mid-burst therefore gains the time it is ahead, `lead` rounded up to whole
   frames at most. It gained up to one frame before. To carry the lead over the anchor would
   amend D-021. The gains of a stream of changes add up. With 0.5 ms of compute in a frame of
   1 ms, 2 s of wall time simulated 2.2 s under a change every 16.7 ms and 3.97 s under one
   every 5 ms.

## How it is judged

- **No trajectory moves in a run without devices,** to the bit, paced or not.
- **Waits and load,** by the shipped loop at `lead = 0.01` over 2 s without devices, on a
  quiet machine, three runs a row. Waits plus overruns fall within 2 of 199, 166, 199, 199
  and 99 for frames of 1, 3, 5, 10 and 20 ms. The load stays at or under 12% of a core.
- **Lateness,** by `design/tools/bench` at `lead = 0`, by the rule of `code_rules.md`.
- **The 8 ms lateness that `probes/pacing.jl` saw.** Frames of 1 ms for 20 s at the default
  `lead`, without a device and with a staging one, three runs each on a quiet machine. A
  frame more than 1 ms past its own deadline is explained, by a collection, a compilation or
  time off the core, or it goes to the user.
- **The yield,** by an unpaced run of a small model with one waiting device. The frame time
  drops, and an input staged on the loop's own thread under `-t 1` still lands.

## Figures

Measured on 2026-12-27 on a quiet machine with its display off, `767523e7` against
`3e31260e`. The rules above were set before the numbers.

- **Waits and load.** The 15 runs waited 199, 166, 199, 199 and 99 times, exactly as
  expected, at 0.9% to 1.8% of a core. **Two of the three runs of 1 ms frames miss the rule
  as written,** with 5 and 4 overruns beside their 199 waits. The rule counts twice a wait
  that wakes more than a frame late, since the next frame top is then an overrun. The debt
  peaked at 0.09 ms.
- **The same with the display on,** in the morning, twice. The second pass waited exactly as
  expected in all 15 runs, with no overrun, at 5.5% to 11.0% of a core. The first took 5.0% to
  12.2%, and one of its runs of 5 ms frames passed the limit of 12%. Two of its runs of 1 ms
  frames had stalls of 31 and 72 ms. It began as the display was forced on, which may be the
  cause and was not tested. Afterwards neither tree had an overrun in 18 s of the old loop and
  54 s of the new one at 1 ms frames, with and without a `sleep` in the wait.
- **Lateness of 1 ms frames at the default `lead`.** In 120 000 frames the worst was 1.06 ms
  late without a device and 1.23 ms with one. All 382 frames past 1 ms followed a wait that
  overslept `margin`. About 6% of the frames, over half of the waits, were past 0.2 ms. The
  8 ms of `probes/pacing.jl` did not come back, and its cause stays unknown.
- **`sleep` oversleeps by 1 ms more with the display off.** The median for a request of 7 ms
  or 17 ms is 2.05 ms with it on and 3.04 ms with it off, over 300 sleeps each. The timer
  also rounds a request up to a whole millisecond. The two together would explain waits up to
  1.04 ms late under a `margin` of 3 ms, an inference and not a measurement. D-480 measured
  2.1 ms. The increment does not cause it, but a paced run of short frames now sleeps where
  it only spun.
- **The yield, with a waiting device under `-t 1`.** An unpaced frame of a small model takes
  0.41 µs for 23.6 µs, and the device gets a turn every 1.03 ms.
- **First run and frame time.** No row is worse. `types_300` is marked 8% better, which two
  installs of one source also show (`../20261227_clock_limit/notes_clock_limit.md`).
- **Lateness by the benchmark, run twice.** No row of late frames or of the worst delay is
  marked, in either run. Late frames came in a few runs of both trees. In 12 runs of
  `allocating` the median went from 0 to 1. One run of the new tree there had a stall of
  38.7 ms, of unknown cause, and 241 late frames, which is the time decision 3 takes to
  repay it.
- **`unwarmed` allocates 3761 bytes a frame for 3755,** marked in both runs. The rows that
  warm up allocate the same or less. The difference is 26 864 bytes a run at every length
  from 2 s to 20 s, so it is a cost of the first run and of no frame.
- **`allocating` has a quarter fewer collections and bytes,** marked in both runs. Its device
  sleeps 2 ms and then allocates, so it goes round about a quarter less often. At frames of
  1 ms the interval of 1 ms passes over every second frame top, as "Open" says.

## The cold review

Eight findings, on `b749b364`. The bookkeeping of deadlines, bursts, debt and anchors held.

- **1, the device served every second frame:** put to the user, who took the cure below.
- **2, the docstring of `run!` on what a device sees, 3 and 4, the pins of the interval and of
  the debt cleared in mid-burst, 7, a `lead` past `Float64`, and 8, the limit in the message:**
  taken.
- **5, the per-frame yield in `code_rules.md`:** taken, with the docs.
- **6, the bound of ruling 6:** corrected above.
- **The survivors.** `device_interval_half` and `debt_kept_through_a_burst` get their pins by 3
  and 4, and `first_anchor_at_zero` a test of its own. So does `no_sleep`, since D-575 has a
  wait serve the devices by its `sleep`. `yield_after_the_wait` and `margin_ignored` show in
  times alone, and `waits_not_counted_in_a_burst_end` in the value of `waited`. The three are
  older gaps, and accepted.
- **The closing check** read the fixes and the docs at `19bf3238` and found nothing wrong in the
  code. Its seven findings on the docs are taken.

## The turn in every wait

**With the interval alone, a device can lose every second frame.** The interval counts
from the end of the last yield, so at frames of 1 ms the next top falls just short of it and
every second top is passed over. With `lead = 0` and the default `margin` the wait is all spin,
so no `sleep` serves the devices either. Under `-t 1` a device that waits on snapshots saw 499
of 1000 for 999 before. With threads to spare and the loop on the main task, a device that
sleeps 2 ms has a turn every 4 ms for 3 ms, since Julia's timers wait for that thread. A
hardware-in-the-loop run is told to set `lead = 0`.

- **The cure:** a wait serves the devices, by its `sleep` where it has one and by a yield
  where it is all spin. The time is idle there, so the cost that item 13 avoids does not arise.
- It adds to decision 2, so it was built and measured apart, and landed as `8f294185` once
  the user had agreed. Its two mutants are caught.

At `lead = 0`, frames of 1 ms:

| | Before the increment | The interval alone | With the turn |
|---|---|---|---|
| Snapshots seen of 1000, one thread | 999 | 499 | 999 |
| A turn of a device that sleeps 2 ms, threads to spare | 3 ms | 4 ms | 3 ms |

- **Lateness by the benchmark, once:** no row of late frames or of the worst delay is marked.
  `allocating` is back at 69 collections and 21 909 bytes a frame, the figures from before.
- **At the default `lead`** the waits sleep, so both trees run the same code. With a staging
  device, 28, 223, 39, 48, 25 and 195 frames of 20 000 were over 1 ms late without the turn,
  and 261, 185, 212, 78, 69 and 230 with it. The counts fall in two groups in both trees, and
  the difference does not pass for proof. The worst frame was 1.24 ms late without it and
  2.52 ms with it.
- **A second long stall,** of 47.7 ms, came in one run of `waiting` without the turn, with 527
  late frames. That makes 2 stalls near 40 ms in 108 runs of the increment, none in 72 of the
  tree before it and none in 36 with the turn. Chance gives as much one time in three, and
  the cause is unknown.

## The benchmark has to change with it

`design/tools/bench/lateness.jl` paces 1 kHz frames and sets its schedule by the earliest
stamp. Under a `lead` of 10 ms the loop runs up to 10 ms ahead, so nearly every frame would
read as late. The script passes `lead = 0` where `run!` takes the keyword, as it already
adapts to the trees before D-566.

## Tests known to move, with their causes

| Where | Cause |
|---|---|
| `test_devices.jl`, "an overrun leaves debt", "the switch to `pace = Inf` forgives" | 40 s of debt is past 100 ms |
| `test_devices.jl`, "debt past five budgets" | its 90 ms of debt is under 100 ms, and the name |
| `test_devices.jl`, "a forgiven debt's warning" | a stall of 100 ms leaves 90 ms of debt |
| `test_diagnostics.jl` | the text of `DebtReanchor`, if pinned |
| comments on a rostered device in eight files | "yields every frame" is no longer true |

Read on `b7f000a3`, not run.

## What the docs owe

§10.7, §12.1, §12.2, the pacing entry of the glossary, `run!` in Appendix B, the per-frame
yield in `design/rules/code_rules.md`, and the
companions `frame_walkthrough.md`, `inbound_periphery_walkthrough.md` and
`time_quantities.md` where they cite either section. The log amends D-021, D-027, D-133,
D-269 and D-535. The user guide's advice on `lead` stays on its bullet of `pending.md`.

## Out of scope

- Reading the rule at a step's start (part 3), the episodes of item 22, and where a paced
  run's loop runs.
