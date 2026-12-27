# Pacing: the increment's notes

Part 2 of `design/increments/roadmap_frame_removal.md`. It lands items 12, 13 and 23 of
`design/increments/20261226_frame_removal/notes_frame_removal.md` with the frame in
place. That file holds the design and its reasons, and this one what the part adds.

## State, 2026-12-27

- Open on the branch `pacing`, from `3e31260e`, the tip of `clock_limit`. The prototype is
  `6db7c0bc` to `767523e7`, and the coordinator has ruled on its choices, below. The timing
  runs and the mutants are next, then the cold review.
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

## Consequences to write into the docs

- By default a paced run with frames under 10 ms no longer waits at each. An input or a
  control change can then sit for `lead` rounded up to whole frames, and a device that waits
  on snapshots sees the last of each burst and few of the others.
- A paced run ends up to one burst ahead of the wall clock, where today it is one frame. A
  run shorter than `lead` on the wall clock never waits.
- `lead` is in wall time, so at pace `p` a burst spans `lead · p` of simulated time.
- With devices, the loop holds its thread for up to 1 ms, one frame and the spin of one wait.
  The spin is at most `margin`, and at most the burst.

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
   caught in mid-burst therefore gains the time it is ahead, `lead` at most. It gained up to
   one frame before. To carry the lead over the anchor would amend D-021 for 10 ms a change.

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

§10.7, §12.1, §12.2, the pacing entry of the glossary, `run!` in Appendix B, and the
companions `frame_walkthrough.md`, `inbound_periphery_walkthrough.md` and
`time_quantities.md` where they cite either section. The log amends D-021, D-027, D-133,
D-269 and D-535. The user guide's advice on `lead` stays on its bullet of `pending.md`.

## Out of scope

- Reading the rule at a step's start (part 3), the episodes of item 22, and where a paced
  run's loop runs.
