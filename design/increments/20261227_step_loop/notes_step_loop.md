# The step loop: the increment's notes

Part 3 of `design/increments/roadmap_frame_removal.md`, the removal itself. It lands every
item of `design/increments/20261226_frame_removal/notes_frame_removal.md` that parts 1 and 2
left. That file holds the design and its reasons, called the design notes here, and its item
numbers are used below. This file holds what the part adds.

## State, 2026-12-27

- Open on the branch `step_loop`, from `5b2d27b6`, in the worktree
  `../Redstone.jl-worktrees/step_loop`.
- Stage a holds `src/` whole at `4cf6e5d3`, and the coordinator has ruled on its choices,
  below. The tests of the core and of stage b went to three more agents, on the branches
  `step_loop`, `step_loop_sweep_a` and `step_loop_sweep_b`, which are merged here. Its probes and notes are in
  `../Redstone.jl-worktrees/step_loop_probes/`, and the old tree is `step_loop_old` there.
- Part 4, the inspector, is built against this branch once the format is final. The two are
  reported together.

## Decisions of the opening

The design notes hold the main ones. The user agreed to these four on 2026-12-27.

1. **A replay also halts where it reaches the recorded `t_end` in force.** Item 9 halts it
   after the step that starts at the last recorded drain. A modified model under an adaptive
   method can have no step's start between that drain and the recorded end, and would then
   take a step past the end. The entries reached by the clock apply first, so an end time
   that a later advance replaced does not halt it. Such a replay may end with a batch never
   applied.
2. **`Trace` says how far the recording ran by two times, in place of `frames`.** One is the
   last drain's, `nothing` where no step ran, and it halts a replay. The other is that of the
   last published boundary, which `trace(sim)` reads as it is called, at no cost to the loop.
   It bounds the `from` that `replay!` takes, and `show` prints the span. The last drain
   alone cannot tell the recording's end from an instant past it.
3. **The docs coin no noun for the instants of `land_at`.** They write "a `land_at` instant".
   "Stop" already names the end of a run, and "landing" an aircraft's.
4. **The tutorial's passages on the frame are rewritten, and the user sees two before the
   report:** "The root and the frame" of chapter 1, and chapter 3's section on a step that
   differs from the frame. Both chapters were closed. The push publishes them.

Settled by the coordinator at the opening, and told to the user:

5. **An episode of item 22 outlives a call of `step!`, and a door starts afresh.** Its state
   lies on the `Model`. The report of a fault that a restored run still shows is filed again,
   since the run is a new one.
6. **`trim!(sim, …)` takes no `land_at`,** as it takes no recording keyword. Its run has none.
7. **`NonfiniteState` loses `boundary` with `StepError`.** Both hold the frame index. The
   `StepError` around it gives `t_entry`.
8. **`CursorFrame` keeps its name,** which means a frame of a call stack.
9. **`land_at` takes any iterable of finite reals, or one real,** kept as a sorted vector of
   `Float64` without repeats. Anything else is refused as `ArgumentInvalid`. In `restore!`,
   the default `nothing` keeps the checkpoint's, and `()` clears them.
10. **A replaying advance cuts at the lesser of its own `t_end` and the recorded one in
    force.** Its own ends the run, as today, and the recorded one only halts the replay. The
    new trace records the one that cut.
11. **Names.** `src/frame.jl` becomes `src/step.jl`, `run_frame!` becomes `run_step!` and
    `frame_diag` becomes `step_diag`. A name of the loop's frame left anywhere is a miss. The
    log, the reports and the records of past increments keep theirs.
12. **No deprecated spelling stays.** Nothing is released.

## Stages

- **a. The core.** `src/` whole, with its docstrings and `src/precompile.jl`, and the tests
  closest to it: `lattices`, `adaptive`, `stepper`, `localization`, `trace`, `failures`,
  `lifecycle` and `descriptor`. The rest of the suite may be red between the stages.
- **b. The sweep.** The other tests, `examples/`, the code blocks of the tutorial and of the
  README, and `design/tools/bench`, which has to run both trees. `Δt_frame = x` becomes
  `h_max = x`. A number that moves is reported with its cause and never adjusted.
- **c. The docs.** Two agents, once the code is final. One takes the spec, the log and the
  companions, and the other the tutorial's prose. Both work from these notes and the code, so
  every ruling enters here with its reason.

## Left to the prototype

- **Whether `Lattice` stays a type,** and what the clock's unit is where an adaptive method
  has nothing discrete. Judged by the fewest fields, each with a reader.
- **The form of the model's position** (item 16). Judged by the time of a step, and by no
  allocation. One definition recovers it from the clock for `init!` and `restore!`.
- **The integers' last position without a frame.** `_last_position` divides by the most steps
  a frame takes, and the longest span between two due instants takes its place. Judged by
  `../20261227_clock_limit/probes/limit_against_bigint.jl`, adapted.
- **What replaces the refusals that name `Δt_frame`** in `bind_schedule`, for an `h_max` or a
  `Δt_base` too fine to count.
- **One home for the 4 ulps** of items 4, 6 and 26, and for the slack of the shaping rule.

## Rulings on the prototype's choices

All fourteen stand.

1. **`Lattice` retires.** `_grid` derives the unit, `h_max` in units, the most steps of a
   span and the longest period, and each reader compiles from it. Rejected: the type, or the
   counts stored on the `Deployment`, a second home for what its fields fix.
2. **The position is a mutable struct on the `Model`, and a span opens at a step's start,
   ahead of the drain.** At a step's end, the refusal of the integers' limit would throw after
   a good boundary. Its time is measured with the performance comparison.
3. **A tie after a restore is refused by the next step,** as in the run it came from.
   `_place!` finds the last instant before the clock, so none is skipped. The design notes put
   the check at the door, which would refuse a state that can still be read.
4. **The integers' limit takes the least `D₀` for the longest span.** No two due instants lie
   farther apart, so the limit is safe and may be lower than the largest safe one. The exact
   gap would take a walk over a hyperperiod.
5. **`localization_reltol` scales the planned length of a whole fixed step,** and the
   difference of its clocks where a cut shortened it. The difference alone moves 77 of 4000
   cases by its rounding, against the rule that such runs keep their trajectory.
6. **`step!(sim)` returns the difference of `Model.steps`,** which the episodes count by too.
   A counter on the `Run` would be a second one.
7. **An advance's `t_end` is recorded just before a step runs.** An advance that takes no
   step leaves no entry.
8. **A count too fine names `Δt_base` or `h_max`,** a derived `Δt_base` too.
9. **A hand-built state whose clock lies before its origin, is not finite or is past the
   integers is refused as `ArgumentInvalid` on `t`.** `CheckpointMidFrame` is gone, and an
   origin out of range is refused so already.
10. **A model with no continuous state takes an adaptive method's steps like any other,** from
    a proposal of `Inf`. Its clock may differ from the old one by rounding, between two due
    instants. The other form needs a second kind of position for this case alone.
11. **The clock counts nothing where an adaptive method has nothing discrete.** Its unit is
    `0//1`, and no origin is refused for range.
12. **`t_plus` takes one step at least,** however short, as before.
13. **A substep cut below `h_min` and rejected is accepted, with its `StepFloor`.** Item 26's
    cut is then treated as a due instant closer than the floor.
14. **Every door starts the episodes afresh, `overlay!` included,** and boundary zero counts
    as step 0.

Corrections asked of the second agent:

- **The loop looks for the first `land_at` instant ahead by `searchsortedfirst`.** It walks
  the vector from its start at each advance, so a script that steps one at a time through a
  long set pays for the whole set at each call.
- **The names `landing` and `next_landing` go,** by decision 3.

Accepted limit, to be stated in the docstring of `replay!`:

- **A modified model under an adaptive method can lose a batch where its replay is resumed by
  `replay!(sim, trc; from = checkpoint(sim))`.** A record whose time falls inside the last
  step taken waits for the next step's start. The new replay starts past that time and reads
  the record as applied. Nothing in the checkpoint or the trace tells the two apart, and to
  apply it again would raise a notice in a replay that must match to the bit. Going on with
  `step!` or `run!` loses nothing, and an identical build never meets the case.

Ruled as the tests were converted:

15. **A step toward an instant that ties with the clock is refused before its attempt,** under
    every method. Part 1 ruled so, and the prototype ran the model once over a step of no
    length under an adaptive one.
16. **`h_max` in base ticks is held at the longest span.** One that holds more ticks than an
    `Int` counts changes nothing past that span, and refusing it as too fine was false.
17. **`Checkpoint` prints its time alone.** Its `boundary` is the next one's ordinal, so a
    printed count of boundaries would differ from the field.
18. **Chapter 3 draws its adaptive flight without `land_at`** and compares the flights at whole
    seconds with it. A cut at each second hides the steps that the method chooses. The frame's
    cuts had favoured `BS3` there. It now takes 431 steps for a gap of 6.3e-4 m/s, and the
    fixed flight 360 for 4.7e-4, so the page's claim of equal cost goes.

19. **A replay halts once it has made the last recorded drain and its clock has reached the
    recording's last boundary.** It amends item 9, which halts it after the step that starts at
    that drain. For an identical build the two are the same, unless the replay's own `t_end`
    cuts it inside the recording's last step. By item 9 that replay could not be resumed: it
    rested at 0.75 s of a recording that ran to 0.8 s. A modified model under an adaptive
    method now covers the whole recorded span, where it could halt a part of a step short.
    Rejected: the limit stated in the docstring, which says that such a replay goes on. The
    recorded `t_end` halts as before, by decision 1.

Accepted, for the report:

- **An adaptive run with nothing discrete can take a sliver of a step at `t_end` or at a
  `land_at` instant.** Its clock is a sum of floats, which can end more than 4 ulps short. In
  equal steps of 1/40 s to 2 s it does. Item 26 calls a wider gap real, so the rule stands. The
  small proposals that follow are the pending item on what a shortened step teaches.

Left as it was, for the report: `t_end` below 0 is refused from a negative origin too.

## How it is judged

- **To the bit.** A deployment whose due instants all lay on frame tops and that took one step
  per frame keeps its trajectory. So does one whose ticks line up with its steps. The old
  tree runs `Δt_frame = h` and the new one `h_max = h`, over random cases under the
  fixed-step methods, with events, ticks and an origin at a Unix time.
  `../20261227_clock_limit/probes/random_bits.jl` is the model for the probe. Any other
  change has a cause that these notes name.
- **A replay, a restore and a run split into calls** match the whole run to the bit, under
  every method, with `land_at` instants and with an end time that cuts a step. The one
  exception is item 4's, a run continued past a `t_end` that cut a step. Under an adaptive
  method item 7's restore at a `t*` is another.
- **No step allocates,** by a count.
- **The comparison of `code_rules.md` pairs runs of equal steps.** The user accepted 80 to 90
  ns more for a step that a frame divided. A run of one step per frame is no slower.
- **The probes of the design notes** give their figures from the shipped loop, among them
  those of `near_stops.jl`, `unit.jl` and `split_notice.jl`.

## Out of scope

- What a shortened step teaches the controller, the first step's estimate, a localization
  budget per event, and guards sampled inside a step. Each has its bullet in `pending.md` or
  is left by the design notes.
