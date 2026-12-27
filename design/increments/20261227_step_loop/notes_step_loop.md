# The step loop: the increment's notes

Part 3 of `design/increments/roadmap_frame_removal.md`, the removal itself. It lands every
item of `design/increments/20261226_frame_removal/notes_frame_removal.md` that parts 1 and 2
left. That file holds the design and its reasons, called the design notes here, and its item
numbers are used below. This file holds what the part adds.

## State, 2026-12-27

- **The code and the docs are done, and the closing check has read them.** It found no fault that a
  shipped method reaches. The gate has passed twice more
  at `cdf0ba3c`, the final code, 16328 assertions under each set of flags. Part 4 is on the branch `step_loop` of `RedstoneInspector.jl`. Nothing is
  pushed.
- The code's tip is `cdf0ba3c` on the branch `step_loop`, in the worktree
  `../Redstone.jl-worktrees/step_loop`. The
  branch starts at `5b2d27b6`.
- The whole suite passes there under the default flags, 16328 assertions for 14893 on the old
  tree. The examples pass, 352, and the docs build with their doctests. `--check-bounds=yes`
  passes there too.
- **The first session handed over here,** at its context limit. This file holds its rulings.
- Part 4, the inspector, is built against this branch once the review's fixes are in. The two
  are reported together.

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

Accepted limit, **since closed by the user's ruling 1 below:**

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

## The user's rulings after the review

**1. The checkpoint carries the time of its run's last drain** (the review's findings 1 and 2). A
replay from it skips the records up to that drain, and applies the later ones. The user ruled
so on 2026-12-27.

- Under an adaptive method, a cut at `land_at` or `t_end` can replace several steps by one. The
  loop cuts the attempt before the error test judges it. The longer attempt could have been
  rejected and shortened, with more boundaries on the way. It happened for 12 of 1000 instants
  on the review's oscillator, all where the method was rejecting attempts.
- So a replay that its own `t_end` ended can jump over recorded drains, even for an identical
  build. `replay!(sim, trc; from = checkpoint(sim))` read those batches as applied and lost
  them, for 362 of 400 end times in a transient (`probes/lost_batch.jl`).
- **It amends items 4, 7 and 26.** Nothing moves before the step that is cut. The checkpoint
  still stores no position.
- **A replay resumed from its own checkpoint does what the same replay does when it goes on,** to
  the bit. No batch is lost, with a modified model either, so the limit accepted above goes.
- The `land_at` that `integrate_substep!` takes for its retries goes. A retry is shorter than the
  attempt it replaces, so it crosses nothing that the first did not.

What the build of it settled:

- **`Run.last_drain` is the value's one home,** written at every step's start, traced or not. The
  trace and the checkpoint read it. `init!` and a restore from a bare `ModelState` leave
  `nothing`, a restore from a checkpoint its value, and `overlay!` the run's own. Where none is
  known, the records before the state's time are skipped, as before.
- **`Trace.last_drain` stays `nothing` where the run took no step,** whatever the run inherited.
- **A checkpoint's last drain lies from the origin to before its state's time,** or it is refused
  as `ArgumentInvalid`. A replay checks its header so too.
- **The value names a drain of the run and not of a recording.** A batch that `live!` drops is
  dropped for good, once a live step has drained past it.

Rejected: *the whole attempt judged first, and taken again up to the instant where it passes*
(`probes/cut_after_acceptance.jl`). It keeps every boundary up to the cut, but for a `t*` in the cut step. The
model is then evaluated past `t_end`, and a source that throws past the end of its data would
fail a run that ends there. It would also keep the limit for a modified model.

**2. Chapter 3 does not compare `RK4` with `BS3`** by their steps or their distance to the
reference. Their orders and their evaluations per step differ, so the comparison says little.
The page shows that the user gives `BS3` a tolerance, that the method picks the steps, and how
the gap to the reference follows the tolerance. It promises no bound on the gap, since the
tolerance holds the estimated error of each step. The rest of ruling 18 stands: the figure
draws the flight without `land_at`.

## Rulings on the cold review

The report's numbers. The gate passed twice at `abd7f510`, 16099 assertions under each set of
flags, and the examples passed, 345. The review's files are in `step_loop_probes/review/`.

- **1 and 2** are ruled by the user, above, with 3 B, the `land_at` that the retries take.
- **3. A fixed step's tolerance scales by its planned length always,** cut or not. It amends
  ruling 5. The reviewer's form keeps the distance between the clocks for a cut step, so a run
  halted at a `t*` inside one would still differ. One length for all needs no comparison.
- **4. `step!(model; land_at)` refuses `NaN`, and `-Inf` has no effect,** as its docstring says of
  an instant already reached.
- **5. A checkpoint takes its own copy of the instants, and a door checks those of a
  checkpoint** as it checks a keyword's. A hand-built clock is refused already.
- **6. The docstrings and the message are corrected** to what the code does.
- **7. A hand-built clock that leaves no room for its span is refused before any write.** The
  check takes the span that `_place!` would open.
- **8. Steps of 4 ulps are a limit that the docs state,** in §10.5 and beside the recipe of
  `t_entry`. At a Unix time they are steps of a microsecond.
- **9. `bits.jl` is committed,** and each probe's head says how it is run.
- **10. The first-session row is looked into,** and then the notes give its reason or the call
  joins the workload.
- **11. The missing tests are added.** The accepted survivors are `instants_from_the_first`,
  `free_span_is_a_tick` and `failed_span_counts_a_step`, for the report's reasons.
- **The suspected one falls.** It was first ruled a fix, that `t_plus` and `t_until` refuse a
  `big"1e400"`. D-572 takes such a time as the clock's limit, and a test pins it.

What the fixes settled:

- **The slow row was the inference of `run!` on a simulation of unknown type,** which a closure
  over a script's global calls for. The old workload held one, until `build` declared its
  return type. The workload now makes that call, and the row shares 37 ms for 142 to 149.
- **A replay checks the instants of the trace's header alone,** the ones it uses. They are
  checked ahead of the checkpoint's mismatches, as a keyword's are.
- **`_check_clock!` compares with the last end that the integers can count.** Helpers shared
  with `_place!` changed four functions for the same verdicts on 66 078 clocks.
- **`t0 = 1//0` is refused as `ArgumentInvalid`.** It threw a bare `DivideError`.

Two more refusals landed with the user's ruling 1. A hand-built state with `t₀ = 1//0` threw a bare
`DivideError`, and `pace = big"1e-400"` became `0.0`.

## Rulings on the docs

- **"Mandatory instant" retires, with its glossary entry.** The due instants are the only ones
  left, so the two terms name one thing. "Due instant" and "span", the stretch between two of
  them, take entries of their own.
- **D-577 adopts what D-445 rejected, a drain at every step's end,** and says so. The reason was that
  input timing would follow the schedule's arithmetic. The trace now records each drain's time.

**Ruled by the user on 2026-12-27, in a session on interpolation:**

- **The framework samples nothing between boundaries,** neither in a run nor in a replay. What
  can be done after the run is not done during it, and the logged signals are enough. D-038
  stands, with no exception for Dormand–Prince. The user guide owes the recipe
  (`design/pending.md`). The evidence is in `probes/interpolation/`, run with the examples' test
  environment and `JULIA_LOAD_PATH="@:@stdlib"`. A cubic spline through the logged signals reads
  as well as the `BS3` flight's own error.
- **Chapter 3 lands the reference on the other flight's instants** (`land_at = flight.t`), so no
  `BS3` flight there is cut. Cuts at whole seconds halved the error they were to measure. It
  amends ruling 18 and replaces the figures of chapter 3 below: 303, 453 and 875 steps with gaps
  of 1.2e-3, 4.1e-4 and 6.2e-5 m/s at `reltol` 1e-3, 1e-4 and 1e-5.

**Ruled at the closing check:**

- **A backend never answers a rejection with a longer step** (D-579). The retries are not cut at
  `land_at`, so a longer one would cross it. `BS3` always shortens. The rule is written in §10.2
  and at `propose`, and the code guards nothing. Rejected: the cut restored in the retries, a
  second one that no shipped method needs.
- **Three figures of one probe differ by its size.** D-584 gives 568 replays of `matches.jl` in 600
  cases, and the figures here 2012 in 2000.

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

## The shape built

- **The grid** (`deployment.jl`). `_grid` derives the unit, the bound, the most steps of a
  span and the longest period. The `Deployment` stores none of them.
- **The position** (`model.jl`, `step.jl`). `Model.position` holds the span between two due
  instants, its count of equal steps and the index of the next. `_place!` alone recovers it
  from the clock, for `init!` and `restore!`. `_open_span!` moves it on.
- **The step** (`step.jl`). `run_step!` opens a span if the last one ended, drains, and takes
  substeps in `_integrate_step!`. The first substep fixes the latest end. The model gets one
  `land_at` instant, which the loop computes from the run's next one, `t_end` and the
  recorded end in force.
- **The 4 ulps** (`table.jl`). `_slack` and `_reached` serve the halts, the cuts and the
  shaping rule.
- **The episodes.** The last faulty step is kept per event and kind (`events.spent`,
  `events.unlocalized`) and for the floor (`floor_step`), counted by `Model.steps`.
- **The trace** (`trace.jl`). Records carry the drain's clock. `Trace` holds `end_times`,
  `last_drain` and `last_boundary`, and `ReplayFeed` the end time in force.
- **`build` declares its return type.** `step!` has two methods, and code that inferred a
  simulation as `Any` compiled the bare model's step at `Any`. Another package's methods then
  threw the package image away. A user function that holds an untyped `sim` still loses its own
  compiled step so, one recompilation, and that was left.

## Figures

- **To the bit, `bits_run.jl` through `both.sh`: 0 trajectories differ in 9000 cases.** 5000
  have a frame of 1 to 12 ticks and any `h_max` up to it, and 4000 have ticks on multiples of
  `h`. 4000 more passed at `4cf6e5d3`. In 96 cases the state overflows at one time in both trees.
- **`matches.jl`: 2000 runs match their replay, restore and split to the bit,** under the
  three methods. It ran again on the fixes, as did `behaviours.jl`, `steady.jl` and
  `bits_run.jl` in both modes, with the same result.
- **A replay that its own `t_end` cut and that is resumed from its checkpoint matches the one that
  goes on, to the bit,** by `matches.jl`. It cut 2012 replays under `BS3` for each of an identical
  and a changed model. 52 and 161 of them had passed over a batch, and none differs. The loss
  in `probes/lost_batch.jl` goes from 362 of 400 to 0.
- **A halt at a `t*` leaves the later clocks alone under a fixed step:** 0 of 3317 differ, and 0
  of 2785 in a step that an instant cuts, for 129 and 133 before ruling 3 of the review.
- **No warm step allocates,** by `behaviours.jl` and by every row of the comparison.
- **The integers' limit, `limit_against_bigint.jl`:** 78 073 deployments, 429 992 origins and
  3.1 million instants, with no fault. The limit is the largest safe one in 80% of the
  origins, and never under 0.38 of it.
- **The design notes' probes on the shipped loop.** `near_stops.jl` under `RK4` gives the
  notes' counts. The others differ, each for a cause that a run confirmed by bringing the
  old figure back:

| Probe | Notes | Shipped | Cause |
|---|---|---|---|
| `near_stops.jl`, `BS3` | 1362, 1362, 1362, 5879, and as written 3305, 6437 | 1362, 1362, 1362, 5890, and 3320, 6452 | the step is bounded after a `t*` |
| `unit.jl`, bounded | 28, 118, 597, 686 | 28, 117, 592, 686 | with nothing due, a step is the clamped proposal |
| `split_notice.jl` | 1529, and 1337 and 1515 with notices | 808, and 743 and 788 | no frame top divides the steps |

- **The comparison, `5b2d27b6` against `77b8ccae`, in `probes/bench/`.** The parts `first_run`
  and `lateness` ran once and `step` twice, the second time on fresh installs.
  - No time is marked worse. `aircraft` is 4% and 3% faster and `types_1` 7% and 5%, marked
    both times. `small` was marked once, so it does not count.
  - The first run agrees within 1% in its four rows. No late step or worst delay is marked.
  - Two allocation figures of `lateness` are marked worse, once: `unwarmed` at 3763 bytes a
    step for 3762, and `allocating` at 70 collections a run for 69. They were not looked into.
- **The comparison again, `5b2d27b6` against the final code `cdf0ba3c`,** for `first_run` and `step`,
  on a quiet machine. Nothing is marked worse and no step allocates. The first runs agree within
  1%. `aircraft` is 2% faster, and `types_1` and `types_16` 5%, all three marked. `lateness` did not
  run again.
- **Mutants.** 48 of the core, 46 caught, and 2 were missing tests, since added. 11 of the
  first sweep, all caught. 50 of the doors and the trace, 49 caught, and 10 more for ruling 19
  and `land_at`, 9 caught. `last_drain_never_halts` hangs in both runs, since it removes the
  only bound of a `run!`, and counts as caught. The reviewer's set ran 23 more, and the fixes 22
  more, all caught. The last drain ran 44, all caught. One of those died at its start with
  signal 11 and was caught when run again. A few of the doors' mutants fall to an older
  test ahead of their pin.

## Tests that moved

No expected number was adjusted. The numbers moved for these causes:

- **An end time is met exactly** (item 4): `t_end = 0.99` ends at 0.99 and not at 1.0.
- **`t_until` halts at or past its instant** (item 6): 0.75 at 0.8 and not at 0.7.
- **A report comes once per episode** (item 22), and **a step is bounded after a `t*`.**
- **`BS3` with nothing due sums its clock,** so equal steps of 1/40 s to 2 s make 82
  boundaries for 81, by the sliver accepted above.
- **The limits of extreme settings moved,** since a span replaces the frame: the largest
  divisor that deploys at phase 0 is `typemax(Int) ÷ 2`, and an anchor of `1//2^40` deploys
  beside `1//3^25`.
- **Chapter 3's flight under `BS3`** (ruling 18).

## What the docs stage owes

The spec, the log and the companions still describe the frame, about 1000 lines of the spec
among them. Beyond the items' own passages:

- **The glossary's entries,** from which `docs/src/glossary.md` is built: `g-frame`,
  `g-dt_frame`, `g-dt_unit` and `g-frame-ordinal` go or change, and `g-mandatory-instant`,
  `g-harmonic-grid` and the others that define themselves by the frame are rewritten. No
  docstring links to the first two. The tutorial's pages do.
- **The log's entries to amend** are listed at the end of the design notes, and D-572 to D-576
  join them, with D-156 for ruling 10. Rulings 3 and 19 amend the design notes' own items, and
  the entries give the ruled form.
- **`design/rules/code_rules.md`:** the caveats on a checkpoint after a `t*`, on a test's
  clock value, on staging and on device-ended runs, the routing row that names `frame`, and
  "frame time" under "Performance".
- **`pending.md`,** whose other bullets name the frame too, and `tools/coinage_inventory.md`.
- **No noun for the `land_at` instants** (decision 3).
- **Steps of 4 ulps** (ruling 8 of the review), and the docstring of `Trace`'s `end_times`, which
  is false for an advance that takes no step and for a replaying one (rulings 7 and 10).

**The tutorial.** The code runs and its outputs are right. The prose is untouched, and these
lines are false, as of `77b8ccae`:

| Page | Lines |
|---|---|
| 1, `aircraft.md` | 140 the heading, 149-159, 167-170, 207, 246, 256-257 |
| 3, `linearize.md` | 163-166, 186, 192-194, 198-203, 209, 212-214, 238, 247-249, 255, 272-277, and the figure (ruling 18) |
| 4, `loop.md` | 79, 303, 313 |
| 5, `autopilot.md` | 260 |
| 6, `engage.md` | 89-90, 209-212 |
| 7, `approach.md` | 45-46, 171-172, 213-214, 216 |
| 8, `replay.md` | 56, 77-78, 92-93, 101, 132-133, 142 |

The flights of chapter 3, by `probes/chapter3.jl`. The gap is the largest from the reference,
in m/s, and the last row's is taken at the flight's own boundaries:

| Flight | Steps | Gap |
|---|---|---|
| `h_max = 1//3` | 360 | 4.7e-4 |
| `BS3`, with the old frame of 1 s | 418 | 4.3e-4 |
| `BS3`, `land_at = 0:120` | 431 | 6.3e-4 |
| `BS3`, no `land_at` | 303 | 1.2e-3 |

The user sees the passages of chapters 1 and 3 before the report (decision 4).

## For the report

What the user was told, or is owed, beyond the shape and the figures:

- The amendment of item 9 by ruling 19, and the replay's halt at a recorded `t_end`
  (decision 1).
- The accepted limits: the sliver of a step
  under `BS3` with nothing discrete, and a resumed adaptive replay with no recorded end that
  passes the last boundary by part of a step.
- `t_end` below 0 is refused from a negative origin, as before the increment.
- The two allocation figures above, which `code_rules.md` leaves to the user.
- Chapter 3's new subject, the tolerance.
- `linearization_walkthrough.md` quotes four names that `src/` no longer has. It is older than
  the increment, and was left.
- The docs' search index passes Documenter's 500 KiB warning limit by about 1 KiB.
- The commits of other sessions that the push would publish, `47f29232` to `5b2d27b6` on
  master, unless they are pushed by then.

## Worktrees, logs and the agents' notes

All under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`:

- `step_loop`, this branch. `step_loop_old`, the old tree at `5b2d27b6`, for the reviewer.
- `step_loop_sweep_a`, `step_loop_sweep_b` and `step_loop_trace`, with branches of those
  names, all merged here. They can go.
- `step_loop_probes`, the probes, the logs, and the agents' notes: `prototyper_notes.md`,
  `tests_notes.md`, `sweep_a_notes.md`, `sweep_b_notes.md`, `trace_notes.md` and
  `finish_notes.md`. `context_watch.py` there prints each agent's context.
- `~/.cache/redstone-bench/5b2d27b6ea-77b8ccae22-a4943bb3`, the comparison's installs.
