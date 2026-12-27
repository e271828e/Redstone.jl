# Roadmap: the frame's removal

`Δt_frame` goes, and what is tied to a frame moves to the step or to the wall clock. The
design is settled with the user. Its rulings, their reasons and the figures are in
`20261226_frame_removal/notes_frame_removal.md`, and the item numbers below are that
file's. This file holds how the work is split, in what order it lands, and what each part
is judged by. The user agreed to the split on 2026-12-26.

## Why it is split

The removal changes the run loop, the public API and nearly every test. In one piece a
wrong result would be hard to trace. Two groups of items do not need the frame gone, so
they land first, with the frame in place. The main part then holds one kind of change,
and a trajectory that moves without a reason of its own is a mistake.

## The parts

| Part | Items | State |
|---|---|---|
| 1. The clock's limit | 18 and 19 | built and reviewed on the branch `clock_limit`, waiting for the user's clearance |
| 2. Pacing | 12, 13 and 23 | built and reviewed on the branch `pacing`, which starts from `clock_limit`, waiting for the closing check and the user's clearance |
| 3. The removal | all the others | not started |
| 4. The inspector | 25, in `RedstoneInspector.jl` | not started |

- **Nothing opens before the abandoned device's work has landed.** The user ruled so on
  2026-12-26. That work changes `src/sim.jl`, `src/control.jl` and `src/devices.jl`,
  which hold the loop and the pacer. It has landed when its bullet is gone from
  `../pending.md`, with nothing of it uncommitted. The notes were read against older
  code, so each part starts from the master of its day.
- Part 1 opens first, since nothing in it hangs on a timing. Parts 1 and 2 do not depend
  on each other. Each is an increment of its own by
  `../rules/increment_rules.md`, with its own report, clearance and push.
- Parts 3 and 4 are reported together, and one clearance covers both pushes.

### 1. The clock's limit

The last frame goes, with the refusals built on it. The check at each step and the guard
on the integers come in. "What it lets go" and "What stays" under items 18 and 19 are the
list to work from.

- The conversions from a time to a frame stay until part 3. A finite `t_end` or count
  past what an `Int` holds is refused today by the check that goes, so the conversion has
  to take it without a throw.
- The shaping rule with no due instant ahead belongs to part 3, since a frame top is
  always ahead until then.
- **Judged by:** no trajectory moves, and the loop is no slower.

### 2. Pacing

`lead`, the yield by the wall clock and the debt forgiven past 100 ms. With the frame in
place the rule of item 12 is read at frame tops, and a burst is `lead` rounded up to whole
frames. Part 3 reads it at the steps' starts with no other change.

- At frames of 10 ms or more the loop waits at every frame top, as it does today.
- **Judged by:** no trajectory moves in a run without devices, and the waits and the load
  of the processor match the figures of `probes/pacing_schedule.jl`.

### 3. The removal

One branch, in three stages.

- **a. The core.** One agent builds the loop, the model's and the simulation's verbs, the
  trace, the checkpoints, the tolerances, the reports, the records and the descriptor,
  with the tests closest to them.
- **b. The sweep.** The other tests, the examples and the tutorial. Most tests give
  `Δt_frame` alone, and `Δt_frame = x` becomes `h_max = x` there. A test whose numbers
  move is reported with its cause and never adjusted by the sweep.
- **c. The docs.** The spec, the log and the companions, once the code is final.

A few points hold for the whole part.

- **Judged by:** a deployment whose due instants all lay on frame tops and that took one
  step per frame keeps its trajectory to the bit. So does one whose ticks line up with
  its steps. Any other change has a cause that the notes name.
- The loop's work per step was accepted by the user, 80 to 90 ns for a step that a frame
  divided. The performance comparison pairs runs of equal steps, not of equal frames.
- `land_at` stays in this part. `t_end` needs the same cut, and the trace and the
  checkpoint would otherwise change format twice.

### 4. The inspector

Its own branch and notes in its own repository, built against part 3's branch once the
format is final. Item 25 says what changes and in what order the two are pushed.

## After it

The first-step estimate comes next. A session of its own, `first-step-estimation-opus`,
was open on 2026-12-26, so the user may have ruled there on something newer than the
estimate's bullet. Ask before opening it. Then come the other items of `../pending.md` that build on
the step control.
