# The clock's limit: the increment's notes

Part 1 of `design/increments/roadmap_frame_removal.md`. It lands items 18 and 19 of
`design/increments/20261226_frame_removal/notes_frame_removal.md` with the frame in
place. That file holds the design and its reasons, and this one what the part adds.

## State, 2026-12-27

- Open on the branch `clock_limit`, from the master of that day. The user settled the
  opening. The prototype is next.
- Part 2, pacing, may open beside it. Both touch `src/sim.jl`, so whichever lands second
  merges master and runs the gate again.

## Decisions of the opening

1. **Nothing limits a run in advance.** The last frame goes, with the refusals of an end
   time, a duration, an instant, a count or an origin for reaching too far. The lists
   "What it lets go" and "What stays" under items 18 and 19 say what leaves the code.
2. **A step whose end would take the clock of its start is refused.** The check stands in
   two places. One is where a span opens, on its two mandatory instants. The other is at
   each step's end, fixed or proposed. The loop runs `while clock.t != t_to`, so a tie
   between two mandatory instants runs no step, and a tick due there is lost in silence.
   Every tie is refused, and none is folded into its neighbour.
3. **The integers have a limit of their own.** Setting the origin computes once the last
   position they can hold, in an `Int` and in the clock's `Int128` arithmetic. A frame
   that would pass it is refused. An origin that leaves no room for the first frame is
   refused at the door, as today.
4. **Both refusals are one new diagnostic kind, `ClockLimit`.** It carries the clock, the
   instant that the clock could not reach and a reason, `:resolution` for a tie and
   `:range` for the integers. `ArgumentInvalid` on `frame!`'s `k` no longer fits, since
   no argument is at fault and part 3 removes `k`.
5. **It is a failure like any other inside a frame.** It arrives as a `StepError` with
   host `:loop` and leaves the model not consistent. The state at the limit can no longer
   be checkpointed, as it can be today. An adaptive method learns of the tie only after
   its attempt, so a refusal ahead of the frame could not cover every case.
6. **A bound too large for a frame index saturates.** A `t_end`, `t_plus`, `t_to` or
   `frames` past an `Int` means "until the clock's limit". `NaN` and the other faults of
   today stay refused.
7. **A deployment still refuses a schedule that cannot count one frame and one period in
   an `Int`,** naming `Δt_base`. Without that, `init!` would refuse every origin and blame
   `t0`. Only the build's early form of it, the end of the trial binding, goes.

## Accepted limits, to be recorded and not cured here

- **`checkpoint` is refused wrongly, as `CheckpointMidFrame`, where a frame is 4 ulps of
  the clock or less.** The slack of `_frames_to` then passes a whole frame. At a Unix time
  that is a frame under 1 µs. Master refuses such a run outright, and part 3 removes the
  conversion.
- **A proposed step near the clock's resolution moves the clock by more or less than it
  integrates.** The clock takes the rounded `t + h`. D-450 kept the difference under an
  eighth of the step, and without it the clock can move by up to twice `h`. Integrating by
  the clock's own difference would cure it and would move trajectories, so it goes to the
  items on the step control.

## Out of scope

- The conversions between times and frames, the shaping rule with nothing due ahead and
  the check of a restore on the first instant after its clock. All three are part 3's. A
  restore here takes its position from the frame index, so it skips nothing.

## Left to the prototype

- Where the last position is stored, and how a frame compares with it at least cost.
- Whether a fixed step's loop has to run by its index. With several steps in a span, a
  step before the last can round onto the span's end, and the loop then leaves without
  the tie of the last one. Decision 2 judges it: every tie is refused.
- What stays of the `Lattice`.

## How it is judged

- **No trajectory moves.** A run that master admits gives the same clocks and states, to
  the bit, under all three methods, with events, with ticks off the frame tops and from
  an origin at a Unix time.
- **The loop is no slower,** by `design/tools/bench` and the rule of `code_rules.md`'s
  "Performance". The rows that the change routes are the first run and the frame time.
- The probes below, without their override, end in `ClockLimit` at the first tie.

## Figures

`probes/ties.jl` and `probes/adaptive_ties.jl` lift the last frame on master and run past
it.

| Run | Seen |
|---|---|
| frames of 0.1 s from 1e15 | 2 of 10 frames tie with the one before, in silence |
| ticks every 0.1 s from 1e15 | 9 ticks run of the 11 due |
| `BS3` at `reltol = 1e-14` from a Unix time, one 10 ms frame | 7531 boundaries, 7 with the clock unmoved |
| frames of 0.25 s and 0.5 s from 1e15, an ulp of 0.125 s | no tie, `checkpoint` refused |
| frames of 1 s from 1e15 | no tie, `checkpoint` taken |
