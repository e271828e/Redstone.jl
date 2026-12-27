# The clock's limit: the increment's notes

Part 1 of `design/increments/roadmap_frame_removal.md`. It lands items 18 and 19 of
`design/increments/20261226_frame_removal/notes_frame_removal.md` with the frame in
place. That file holds the design and its reasons, and this one what the part adds.

## State, 2026-12-27

- **Landed.** The user cleared the report, and master was pushed at `3e31260e`. The prototype
  is `be945739`. The spec and the log carry the result as D-572.
- The user has seen the rulings that the report named, among them the halts near the
  clock's resolution and the divisor of `typemax(Int)`.
- Part 2 branched from `3e31260e` before the merge, as the user asked.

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

**In short.** No frame allocates, and that is a count. No loss of speed was found, in a
frame or in a first run. The measurements cannot show that there is none. One row,
`types_300`, first read 3.3% slower. That figure compared two compiled copies of the code,
and copies of one and the same source differ by more than that.

#### What is measured, and how

The question is whether the change makes a frame slower. `design/tools/bench` takes two
revisions, here master at `84f6c0f8` and the prototype at `be945739`, and times the same
models on both.

1. **An install.** The tool writes each revision to a folder of its own. Julia compiles
   the package there once and saves the machine code on disk, as the package image. Every
   later run loads that file. One folder with its image is called an install below.
2. **A run.** A fresh Julia process loads one install and times every row, on one thread.
   For a row it first runs the model for a while, so that everything is compiled. It then
   times a stretch of about 20 ms, 25 times over, and keeps the fastest. Other work on the
   machine can only add time, so the fastest is the least disturbed. Divided by the frames
   in the stretch, it gives the time of one frame.
3. **A comparison.** Eight runs of each install, in turns, so that a machine that warms up
   or slows down affects both alike. The table shows the median of the eight. The spread
   is the slowest run less the fastest.
4. **A mark.** Runs of one install scatter too, so a difference of two medians may be
   chance. The tool pairs each run of one tree with each of the other, 64 pairs, and
   counts which is faster. If nothing differs, the pairs split about evenly. It prints a
   `*` where at most 4 of the 64 go the other way. Chance does that once in 400 rows at
   most.

The rows are models of two kinds:

| Row | What runs |
|---|---|
| `small`, `aircraft`, `repeated`, `distinct` | whole simulations, with their snapshots and their log |
| `types_1` to `types_300` | the frame loop alone, over 1 to 300 tiny components, each of its own type |
| `events_1` to `events_100` | the frame loop alone, over units with two events each |

In the second kind the components do almost nothing, so the row shows what the loop itself
costs. The change adds a few comparisons to a frame. They should take a few nanoseconds,
the same for 1 component as for 300.

The rule of `code_rules.md` is that a difference counts when the tool marks it and a
repeat marks it again.

#### The first experiment: three comparisons

The frame time was compared three times, and the first run once. The first run is the time
from `build` to the end of a first `run!`, compiling included. No row of it was marked,
and the medians of its four models agree within 1%. The rows of the frame time that were
marked at least once:

| Row | First, ns | Second, ns | Third, ns |
|---|---|---|---|
| `types_300` | 3378 → 3501 `*` | 3402 → 3574 | 3417 → 3503 |
| `types_1` | 129 → 121 `*` | 129 → 121 `*` | 129 → 121 |
| `aircraft` | 592 → 585 | 597 → 581 `*` | 593 → 586 |
| `events_100` | 8387 → 8204 `*` | 8352 → 8411 | 8500 → 8336 |

By the rule, `types_300` passes, since no repeat marked it again, and `types_1` counts as
6% faster. The coordinator did not leave it there. `types_300` was slower all three times,
so the three were pooled into 24 runs a tree. The difference was then 3.3%, about 110 ns,
and far past what chance explains (z = 4.4 in a rank sum).

**The pooling was the mistake.** The test asks whether these two sets of runs differ. The
question was whether the two sources do. The tool keeps its installs, so all 24 runs of a
tree loaded the same image. If an image happens to be slow, all its runs are slow, and
more of them only measure that image more exactly. It is like weighing one apple of each
of two trees 24 times. The scale's error averages out. Which tree bears heavier apples
stays unknown. The number that counts is the number of apples, and here it was one of
each.

#### The second experiment: more installs of one source

`probes/installs.py` made a second install of each source and timed all four in turns, 8
runs each. Part 2 later timed part 1's final source, equal to the prototype but for
comments, from a third install (`probes/third_install.jsonl`, its `old` runs). For
`types_300`:

| Source | First install | Second install | Third install |
|---|---|---|---|
| master | 3430 ns | 3660 ns | |
| prototype | 3460 ns | 3559 ns | 3731 ns |

- **One source differs from itself by 230 ns and by 271 ns,** more than twice the loss in
  question. The tool's own test separates master's two installs.
- **The sign depends on the pair.** The prototype is 0.9% slower between the first
  installs and 2.8% faster between the second.
- **The two ranges overlap,** so nothing ties the loss to the source.

The other rows of the four installs say how far each can be trusted:

| Row | Master, two installs | Prototype, two installs | Prototype against master, each pair |
|---|---|---|---|
| `small` | -0.2% | +1.4% | -1.4%, +0.2% |
| `aircraft` | +2.7% | -0.1% | -0.7%, -3.3% |
| `repeated` | +0.3% | +0.1% | -0.2%, -0.5% |
| `distinct` | -0.4% | +1.9% | -2.0%, +0.2% |
| `types_1` | -1.2% | +2.3% | -5.7%, -2.4% |
| `types_16` | +3.5% | +4.0% | -4.6%, -4.1% |
| `types_64` | -3.4% | +4.0% | -2.5%, +5.1% |
| `types_300` | +6.7% | +2.9% | +0.9%, -2.8% |
| `events_1` | -3.2% | -2.3% | +0.5%, +1.5% |
| `events_20` | -4.1% | -2.7% | +1.1%, +2.5% |
| `events_100` | -0.9% | +0.5% | +0.3%, +1.7% |

The first two columns compare a source with itself, so they should read zero. What they
read instead is the error of any single comparison of two installs.

**Why two installs differ is not known.** The machine code may lie at other addresses,
which changes how the processor's caches and branch prediction serve it. A loop that calls
300 functions in turn would feel that most. This is a guess, and nobody looked at the
code. Two installs do not always differ either. When the tool was new, it compared
`8b190684` with itself and found 0.8% on this row.

#### The third experiment: one change taken out at a time

`probes/variants.py` timed `types_300` on the prototype with one part of its change
removed, and with all of them removed (`probes/make_variants.py`), 10 runs each.

| Tree | `types_300` |
|---|---|
| master | 3719 ns |
| prototype | 3519 ns |
| the span ends by the clock again | 3458 ns |
| no checks for a tie | 3456 ns |
| no check on the last position | 3450 ns |
| none of the three | 3483 ns |

It decides nothing. Each variant is one more install, so its 36 to 69 ns may be the
variant or the install, and installs of one source differ by 100 to 271 ns. The gains do
not add up either. Without all three parts the row gains less than without any one of
them. The table does not show that a part is free. It shows no part that costs more than
installs differ.

#### What can be concluded

- **A frame allocates nothing,** in every row, run and install. It is a count of bytes, so
  neither scatter nor the install enters it.
- **The 3.3% on `types_300` is no evidence against the change.** Nor are the 8% that part
  2 gained on that row evidence for its own.
- **A large loss is unlikely.** Between the four installs, the prototype against master
  stayed between -5.7% and +5.1% in every row and pair. For the four whole simulations it
  read at most 0.2% slower there, and one source differed from itself by at most 2.7%.
  A single comparison can stray further. `distinct` read 4% slower in the third of the
  first experiment, unmarked, and 0.6% faster over the three.

#### What cannot be concluded

- **That the change costs nothing.** A loss of a few percent, in the bare loop or in a
  whole simulation, could be there unseen.
- **That it made anything faster.** `types_1` and `types_16` read lower in all three
  installs of the prototype than in both of master's. With two installs against three,
  chance alone sorts them so completely in 1 case of 5.
- **Anything about the first run beyond its one pair of installs.** How much installs
  differ there was not measured.

#### What it means for the tool

**A repeat from the same cache folder does not check a mark.** It times the same two
images again. The rule of `code_rules.md` asks for such a repeat, and it let `types_1`
through as a gain.

What would check a mark is more installs, not more runs, with each install counted once,
by its median. If nothing differs, chance still separates 2 installs from 2 in 1 case of
3, 3 from 3 in 1 of 10, and 6 from 6 in 1 of 462. The last is the first to meet the tool's
own bar of 1 in 400. This is a proposal for the user to weigh. Nobody has tried it, or
tested whether deleting the cache folder is enough to give an install that differs.

The runs of the four installs and of the variants are in `probes/installs.jsonl` and
`probes/variants.jsonl`. Those of the three comparisons were deleted with the scratch, and
only the medians above are left.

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
  The limit was the largest safe one each time (`probes/limit_against_bigint.jl`).
- It ran 3000 random cases more of "no trajectory moves", with origins up to master's own
  limit. Master admitted 2445 of them, and none differs. The probe is `probes/random_bits.jl`, and
  `probes/random_bits_compare.py` compares its two outputs.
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
