# The clock's limit: the increment's notes

Part 1 of `design/increments/roadmap_frame_removal.md`. It lands items 18 and 19 of
`design/increments/20261226_frame_removal/notes_frame_removal.md` with the frame in
place. That file holds the design and its reasons, and this one what the part adds.

## State, 2026-12-27

- On the branch `clock_limit`, from `84f6c0f8`. The user settled the opening. The
  prototype is `be945739`, the coordinator has ruled on its choices, below, and the cold
  review and the closing check are done. The spec and the log carry the result as D-572.
  The user's clearance is left.
- **The user has asked that part 2 start from this branch's tip once the report is
  ready, before the merge.** The session `frame-removal-part2` waits for that message. It
  asks for the tip, whether the gate passed on it, any open finding, what changed in
  `_advance!`, `run!`, `wait_deadline!`, §10.7 and §12.2, and whether the machine must
  stay quiet. After it, that session is told before any commit is added here.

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

- **The recipe of a `StepError` can overshoot at the same clocks.** It says to advance to
  `t_entry`, and the slack of `_frame_at` can carry that call into the failing frame. Part
  3 removes this conversion too.

- **`t_end`, `t_plus` and `t_to` can halt up to 4 ulps of the clock from their instant,**
  a whole frame or more where a frame is no longer than that. The cold review reproduced it.
  From 1e15 with frames of 0.25 s, ten frames asked for by each came out as 8, 8 and 12.
  Nothing is thrown. The 4 ulps are the width that item 6 of the frame's removal gives
  an instant to be reached, so the miss is within that ruling. Master refused such runs.
  At a Unix time it takes frames under 1 µs.
- **`frame!` with a `k` that is not the next frame gets a `ClockLimit` whose text is
  false.** The docstring says that `k` is unchecked. On master such a call could fail to
  return. Part 3 removes `k`.

## Out of scope

- The conversions between times and frames, the shaping rule with nothing due ahead and
  the check of a restore on the first instant after its clock. All three are part 3's. A
  restore here takes its position from the frame index, so it skips nothing.

## Rulings on the prototype's choices

The user has not seen these.

1. **The clock stores the limit, `last_position`, computed where its origin is set.** A
   frame compares its end with it, widened, since `frame!` does not check its `k`.
   Rejected: computing it at every frame, a division in 128 bits. A reversal touches
   `Clock`, `_last_position` and `run_frame!`.
2. **A fixed-step span ends by its index, and a due tick runs only there.** By the clock,
   an earlier step that rounds onto the span's end hides the ties after it and runs the
   tick a step early. A proposed step still ends the span by the clock. A reversal touches
   the loop of `_frame_steps!`.
3. **The `Lattice` keeps `unit`, `frame`, `base` and `bound`.** Its check on one frame and
   one period is a line of `_lattice`. Part 3 decides whether the type stays.
4. **`ClockLimit` carries the unreachable instant exact, as a `Rational{BigInt}`.** At a
   tie its float is the clock's own and would hide how short the step was. It is built
   only where the throw is.
5. **`:range` is refused before the drain,** so the frame index stays at the last frame
   completed and no staged input is applied by a frame that cannot run.
6. **A fixed step is checked before it integrates and a proposed one after its attempt.**
   One check after both would run model code over a step of no length.
7. **One check of the origin serves `init!`, `trim!`, `linearize` and `restore!`.** It
   refuses only where the integers cannot count one frame, so it admits origins that
   master refused, such as `1//typemax(Int)` with frames of 10^5 s. An origin so large
   that its first frame ties is admitted and fails in the run.
8. **A state built by hand, with a clock past the integers' last frame, is refused as
   `CheckpointMidFrame`.** Its message calls the clock short of the frame's top, which is
   wrong there. No door makes such a state, and part 3 retires the kind.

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

### Performance

`design/tools/bench` compared `84f6c0f8` with `be945739` on a quiet machine, the first run
once and the frame time three times. No first run changed, and no frame allocates. No row
of the frame time was marked slower twice. Pooled over the three, 24 runs a tree:

| Row | Master | Prototype | Change |
|---|---|---|---|
| `small` | 886 ns | 875 ns | -1.2% |
| `aircraft` | 593 ns | 584 ns | -1.4% |
| `repeated` | 8270 ns | 8297 ns | +0.3% |
| `distinct` | 5629 ns | 5593 ns | -0.6% |
| `types_1` | 129 ns | 121 ns | -6.0% |
| `types_64` | 749 ns | 732 ns | -2.3% |
| `types_300` | 3408 ns | 3519 ns | **+3.3%** |
| `events_100` | 8390 ns | 8297 ns | -1.1% |

**No row shows a change of the source, `types_300` included.** Its median was slower in all
three comparisons, and the pooled runs separate at z = 4.4. But the three reused one install
of each tree, so they compared two compiled images. `probes/installs.py` then timed two
installs of each source, 8 runs each, in turns:

| Source | The tool's install | A second copy | Difference |
|---|---|---|---|
| master | 3430 ns | 3660 ns | 230 ns, separated |
| prototype | 3460 ns | 3559 ns | 100 ns, not separated |

- Two installs of one source differ by twice the loss. The rule, set before the numbers,
  was that the layout of the code is then the finding.
- Reverting the loop's hunks one at a time recovered 36 to 69 ns, and all three together 36,
  so no hunk explains the row.
- The rows that read faster carry the same doubt, and nothing is claimed for them.
- **A repeat of `design/tools/bench` from the same cache folder is no independent evidence
  for a small mark.** It measures the same two images again. The rule of `code_rules.md` asks
  for just such a repeat, which is for the user to weigh.

### Mutants

The set `mutants_clock_limit.py` holds 32, all caught. Two survived the first run and were
missing tests, added in `0038a80d`. Two fall to a test ahead of their own pin,
`conversion_throws` and `conversion_throws_on_nan`, since each breaks more than its pin
covers.

## The cold review

It read `2dd6c734` and found no wrong trajectory, no silent tie and no fault in the
integers' limit.

- The gate passed on that tip, 14784 assertions under each of its two sets of flags, on
  Julia 1.13.5. So did the examples, 344, and the docs build.
- It compared the limit with `BigInt` over 57 099 random deployments and 338 000 origins.
  The limit was the largest safe one each time.
- It ran 3000 random cases more of "no trajectory moves", with origins up to master's own
  limit. Master admitted 2445 of them, and none differs.
- Its set `mutants_review.py` holds 20. Seven showed missing tests, among them the base tick in
  the limit's period and a property that a retired test took with it, that `t_plus` runs at
  least one frame. All seven are added. `proposed_span_ends_by_length` and
  `duration_saturates_at_first_frame` survive and are accepted, since the slack makes the
  first equal and no run reaches the second.

The closing check read `87ee8ea7`. It found no fault in the code or the tests, and five in the
docs, all fixed. The gate passed there, 14799 assertions under each set of flags, with the
examples, the docs build and the battery. Only files under `design/` have changed since.

## Found on the way

- **A test of `test_lifecycle.jl` may be flaky,** the one of a spawned run without devices, in
  a child process. It failed once under the mutant runner, where
  that process exited early. It then passed on its own with the same mutant.
- **The excerpt of `_frame_steps!` in `companions/frame_walkthrough.md` is out of date,** and was
  before this work. Part 3 rewrites the function, so its docs stage takes it.
