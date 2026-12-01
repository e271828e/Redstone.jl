# Notes: the tutorial's increment 4, the tracker

Increment 4 of `../roadmap_tutorial.md`: chapter 9's model, which replaces
`closed_loop`, with its testset, the companion's numbers and its page. This
file takes each ruling as it is made, with its reason, and becomes the
increment's record once the prototype is settled. Sections 1 and 2 are
written; the shape built, the measurements, the pins, the bookkeeping and
the cold review's charter follow with the record.

## 1. The state on 2026-12-01

- **The prototype runs in two parts, in series.** The first prototyper built
  the model, its testset and its measurements. A second agent builds the
  page's code blocks on the ruled model, in the same worktree, from the
  first one's notes. The split is the coordinator's: the model holds the
  unknowns, the page follows its shape, and increment 3's prototypers ended
  above 310k tokens on pages alone.
- **The division of the work** is increment 3's, assumed and not yet
  confirmed by the user: the coordinator writes the page's prose, and
  high-tier agents do the rest.
- The worktree is
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4`, detached at
  `9b33047a`, with the probes, the mutant driver, the logs and the
  prototyper's notes in `tutorial_4_probes/` beside it. The patch is
  `prototype.patch` there, the worktree's `git diff`.
- The first prototyper reported at 334k tokens. Its gate, on Julia 1.13.3 as
  `julia --startup-file=no --project=examples -e 'using Pkg; Pkg.test()'`:
  313 of 313 in 40.8 s, against 270 of 270 at the tip. Sixteen mutants ran,
  each alone, and all turned red.
- The user ruled on every reading on 2026-12-01, section 2. The prototyper
  was resumed for K8 and K9 and ran the gate after them: 315 of 315 in
  42.2 s (`gate3.log`). The model's patch is then +413 −299 over three
  files under `examples/`, kept as `prototype_model.patch` beside
  `prototype.patch`, which the page's agent will overwrite.
- **What the coordinator did not verify.** Every figure, the gate and the
  mutants are the prototyper's. The coordinator checked that the patch
  equals the worktree's diff.
- **An investigation runs beside the increment**, by K10, in the worktree
  `tutorial_4_inv` with its probes in `tutorial_4_inv_probes/`.

## 2. The rulings

Each was a reading of the prototyper or of the coordinator, put to the user
with a recommendation. The user took every recommendation on 2026-12-01. K2
began as the user's own lean, given while the prototype ran.

**K1. The names.** The enum is `FlightMode` with the instances `MANUAL`,
`CASCADE` and `TRACKER`. `Select` names an input after each instance, so a
wire reads `"δe_pilot" => "select_δe/MANUAL"`. The selection's function is
`mode_selection(solution)`, kept under the child name `selection`, so
chapter 6's paths stand. The tracker's group is `tracker(linearization)`
with its leaf `lqr`. The root is `flight_modes(solution, linearization)`
under the root input `mode`, and its initial condition is
`manual(solution)`. This retires the roadmap's open decision. Rejected:
- `Controller` with `PILOT`, `CASCADE` and `LQR`, the functions `selector`
  and `lqr_controller`, the root `two_autopilots` and the condition
  `in_hand`. An instance named `PID` is not available beside it, since the
  module imports `Library.PID`.
- The names `closed_loop` and `trimmed` kept for the new root and its
  condition, which the user raised. The signature changes in any case, from
  `(solution, gains)` to `(solution, linearization)`. Every model since
  chapter 4 is a closed loop, so the name says nothing of chapter 9, and an
  older record that cites `closed_loop` would then point at another model.
  The condition starts in `MANUAL`, as `hand_flown` starts by hand, where
  `trimmed` held the cascade in command.

**K2. The INS measures the flight path angle from chapter 5 on.** The
tracker's state is `(V, γ, θ, q, h)`, and `sensing` measured everything but
`γ`. `sensing` gains the input `γ`, the children `ins/γ_noise`, with seed
13, and `ins/γ_meas`, and the output `γ_meas`, at `θ`'s density,
5.0e-9 rad² s, which reads 0.0005 rad per sample at 50 Hz. `feedback_wires`
gains `"plant/γ" => "sensing/γ"`. The INS carries it because an INS gives
the velocity vector, which holds the angle. Chapters 5 to 8 then carry a
measurement nothing reads until chapter 9, an exception to R19 that the user
accepts so that `sensing` is one function across the arc. Chapter 5's page
justifies it by the sensor and not by chapter 9, since rule 21 forbids a
promise. The exception is a ruling on the arc and goes to the roadmap with
the record's docs commit.
- What it costs the tracker, on the 50 m step with the noise on: the peak
  is 1052.278 m against 1052.327 m on the true state, and the late altitude
  error 0.057 m against 0.044 m.
- What it moves in chapters 5 to 8: the count of unanchored components,
  14 to 16; the divisor tables, the noise-off equality, the per-sample
  deviations and the correlation check, which each gain `γ`. Every flight
  figure is bit-identical, since a noise draw depends on its seed and its
  tick count alone. `autopilot.md` and one line of `engage.md` no longer
  match and are edited with the page.
- Rejected: `γ` read from the plant, which R26 ended for the cascade
  (`alt_gamma_from_plant.patch`, with its figures beside it); a `γ`
  measurement behind a keyword of `sensing`, or in a group of chapter 9's
  own, either of which gives the arc two sensing models; and the `γ` column
  of `K_fbk` zeroed, which flies well and is no longer the LQR design.

**K3. The tracker runs at the IMU's multiplier**, 200 Hz at the pages' base
tick. One component reads three sensors at three rates, so R26 does not
decide its rate. Rejected: the air data's multiplier, where the loop
diverges; and the INS's, where it limit-cycles, with an elevator deviation
of 0.33 to 0.35 rad. The cause of the second is K10's to find, and the
record states none until it reports.

**K4. Every `Tt` stays 0.02 s, with one latch at the air data's
multiplier**, as `selection` has. Two `Fn` components inside
`mode_selection` derive each controller's `engaged` from the latched mode.
Between the two controllers the handovers are clean: in steady flight the
elevator moves at most 4.4e-4 rad behind its actuator, below the tracker's
own jitter of 6.4e-4, and mid-climb 9.5e-4. A hand-back to the pilot jumps
by the gap the pilot holds, by design. Rejected: the latch at the base
tick, which shrinks the jumps into the tracker and raises the throttle's
jump back to the cascade to 6.2e-3, and under which a staged mode no longer
reaches every controller on one tick; and the latch at the INS's
multiplier, whose figures are mixed (`p05_handovers_latch4.out`).

**K5. The model has no ground.** It stands at `piloted`'s level, with no
`GroundContact`, since the flight ends at chapter 8.

**K6. Nothing is retuned.** The cascade's gains, the tracker's weights and
every `Tt` are kept. No figure forced a change.

K6 is superseded for the tracker by K11.

**K7. The page builds the design loop by hand.** The continuous `LQRTracker`
on the plant is about twelve lines of `Group`, and its eigenvalues match
the design's to 4.6e-14, with a DC gain of identity. The testset's helpers
`design_loop` and `design_taps` pin it. Rejected: a name in the package,
such as a continuous tier of `tracker`, for a loop the page shows once.

**K8. The tracker's pack wires are written by hand, and `tracker` checks
the labels.** `lqr_gains` now orders its weights by the linearization's
labels, so the wires were the one place left where a reordered tap set went
wrong in silence. `tracker` refuses a linearization whose state labels are
not `(V, γ, θ, q, h)` in that order. The prototyper extended the check to
the output labels `(h, V)` and the input labels `(δe, δt)`, since the pack
of `z` and the unpack of `u` rest on their order the same way. The pin is
`@test_throws ArgumentError` on a permuted tap set, and the mutant that
deletes the check turns it red (`mutants_label.out`). Rejected: wires built
from `linearization.x_labels`, at the cost of a block the reader cannot
read.

**K9. The examples' module drops its unused imports**, `Source` and `Step`
among them, unused since before this work, at the user's request. They
leave in this increment's patch, which already edits those lines.

**K10. Two findings go to an investigation of their own**, by a top-tier
agent, at the user's request. Neither blocks the increment, and its patch
carries nothing for them. The report will be dated, under `../../reports/`.
- The 50 Hz limit cycle of K3. The prototyper names the actuators' rate
  limiters at the base tick as the cause, since moving them to 50 Hz cures
  it. That shows a dependence and no mechanism.
- With the tracking delays bypassed, the cycle through `Select` is one
  `AlgebraicCycle` classed `:artificial`, where chapter 6's `Switch` gives
  two classed `:real`. The loop closes once the mode leaves `MANUAL`, and
  `../../rules/code_rules.md` says such a cycle is never `:artificial`. The
  testset pins the cycle and its seven members and leaves the class
  unpinned.

**K11. The tracker's design is retuned to be robust**, the user's ruling
on reading the first investigation, which supersedes K6 for the tracker.
The design K6 kept leaves 5 to 7 ms of delay against the elevator's rate
limit: at the chapter's rates the 50 m step settles with 5 ms of added
command delay and cycles with 7.5 ms, and the old `closed_loop` flew at
50 Hz only because a limiter at the controller's own rate hides that
delay. The measure of robust, the candidates and the chosen weights come
from a design study by the first investigator, resumed, and are recorded
here when they are ruled. Every pin and every number of chapter 9 moves
with the weights. The cascade's gains stay.

**K12. The design is the study's B.** `lqr_gains`' default `qx` takes
0.1 rad for `γ` and `θ` and 0.5 rad/s for `q`, where it had 0.05 and 0.2,
and nothing else changes. The study is
`../../reports/20261201_limit_cycle_and_select_verdict/design_study.md`.
Robust has two binding measures there: at least 6 dB and 45° with the
actuator's lag and the tracker's hold in the loop, at 50 Hz; and at least
20 ms of added command delay before the rate-limit cycle appears on steps
of 50, 100 and 200 m. B reads 56.5° and 19.6 dB at 50 Hz, where K6's
design read 35.3°, and tolerates 80 ms on the built model, where it
tolerated 5. The fastest pole moves from −23.5 to −6.7 rad/s. On the 50 m
climb the study gives a peak of 1052.64 m, 31.1 s to stay within 1 m and
an airspeed excursion of 1.32 m/s, against the cascade's 3.90. The
crossover sits a factor of 1.9 below the actuator's bandwidth, short of
the rule of three, which the companion states. A high-tier agent applies
B to the worktree, derives every pin of chapter 9 again and adds a testset
that pins the second measure, with K6's weights as its mutant. Rejected:
- E, the elevator at 0.07 rad and `q` at 0.5 rad/s, the one candidate
  that meets the rule of three. It overshoots the 50 m step by 10 m and
  settles no sooner than K6's design.
- A, the angles alone, which leaves the 50 Hz tracker under 45° and the
  fast pole where it was.
- C and D, which buy nothing B lacks for more overshoot.
- A design model that holds the actuator's lag, which the weights make
  unnecessary and which would add a state the tracker does not measure.

**K13. The two fixes run beside the increment, in a second session.** The
user accepted the classifier's cure and the refusal at `stage!` on
2026-12-01 and asked that they not wait. Neither touches `examples/` or
`docs/`, and the increment touches neither `src/` nor `test/`, so the
three build in parallel worktrees. Landings on the real tree are serial,
the two fixes run one after the other since both add a log entry, and the
pin on chapter 9's bypassed cycle lands with whichever of the classifier's
cure and this increment comes second. Their charter is two bullets of
`../../pending.md` and the two reports. This session does not run them.

## 3. The page and the investigations, unruled on 2026-12-01

- **The page's code is built.** The second prototyper reported at 338k
  tokens. `docs/src/tutorial/tracker.md`, "A second controller", holds
  every function text for text as the package ships it. The docs
  environment gains `ControlSystemsBase` and `StaticArrays`. The docs build
  is green in the worktree, and the examples' gate reads 329 of 329 with 14
  new assertions. Eleven mutants ran, and each new pin has one that turns
  it red. Its probes and notes are `tutorial_4_page_probes/` beside the
  worktree.
- **The prose is written**, by the coordinator, for 32 of the page's 34
  paragraphs and for the sentences of `autopilot.md`, `engage.md` and
  `index.md` that K2 and the new packages made false. The two left are the
  closing check's, which wait for the ruling on the refusal below. The
  site built green after the prose, with chapter 9's outputs unchanged.
  `prototype.patch` is the whole increment, 9 files, +963 −313, and
  applies to the real tree.
- **The page's readings, put to the user and not yet ruled.** The file's
  name and title; `K_fbk` alone printed; the two new packages; the
  refusal shown, which is the page's own `TRACKER` passed to the package's
  model and which the coordinator recommends dropping for one sentence;
  the tracker's elevator noise shown; two figures; a climb per controller
  and the first prototyper's tour; the check against the package on the
  tracker's climb.
- **A check on the tour.** After the handover at 65.2 s the elevator
  command moves about 0.03 rad in 0.1 s, where the tick's jump is 0.0043.
  The coordinator guessed the air data's staircase through `K_fbk`, and
  the page agent's probe broke the guess (`p05_transient.jl`,
  `p05b_ticks.jl`): the move is the tracker's state feedback at the INS's
  ticks, and a standby controller matches the command's value and not its
  slope. The page claims the tick's jump alone and says so.
- **K10's report** is
  `../../reports/20261201_limit_cycle_and_select_verdict/report.md`, with
  its probes. Neither finding is a fault in how the framework runs a
  model. The 50 Hz limit cycle is a rate-limit oscillation of the loop,
  which a plain copy of the loop outside the framework reproduces to
  3e-11 m. The verdict through `Select` is the classifier tracing each
  member once at the probe point; the build refuses the cycle whatever the
  label. The user has not ruled on either: whether the design stays as
  thin as it is, and whether the classifier's cure, prototyped as
  `probes/g04_cure_tracer.patch` there, lands now, later or as a bullet.
- **A third finding has an investigator of its own**, a second top-tier
  agent, at the user's request: `stage!` with an enum instance of another
  module is dropped in silence, where a condition refuses the same value
  as `ConditionResolution`. Its worktree is `tutorial_4_inv2` and its
  probes `tutorial_4_inv2_probes/`. Its report is
  `../../reports/20261201_staged_write_dropped/report.md`, with its probes.
  The drop is what the spec prescribes (§11.4, D-200): the write is
  discarded at staging and recorded as `EntryTypeMismatch` in the harness
  writer's diagnostic cell, which a user reads at `latest(sim).status`
  and which the simulation's display does not show. Beside it sits a fault
  of the code: `run!` zeroes the diagnostic account of the run it
  continues, against §11.8, which erases that record in the tutorial's own
  script shape, `step!`, `stage!`, `run!`. The report proposes a refusal
  at the harness writer's caller, which amends D-200 and D-105 and needs
  the user's ruling, and the account's fix, which conforms the code to the
  spec. Both are prototyped there, with the gate green at 11300 of 11300.
  The user has not ruled.

## 4. The retune, applied

A fresh high-tier agent applied K12 in the worktree and reported at 238k
tokens. Its report is `tutorial_4_retune_probes/report_1.md` beside the
worktree, with its probes, its notes and both mutant drivers' logs.

- **The gates in the worktree.** The examples' runner reads 337 of 337,
  329 and 8 new assertions. The docs build is green. No pin of chapters 4
  to 8 moved, and none of the cascade's on chapter 9's model.
- **The pins that moved** are the report's section 2, old value beside
  new. The 50 m climb under the tracker now peaks at 1052.642 m, stays
  within 1 m from 31.1 s after the step and strays 1.321 m/s in airspeed,
  now a dip. The tour's jumps between the controllers read 0.0025, 0.0028
  and 0.0058 rad on the elevator. The tracker's command moves up to
  0.0104 rad between snapshots, and 0.00044 behind the actuator.
- **K11's testset** pins that the 50 m step settles with 20 ms of command
  delay before the actuators, and with the tracker at the INS's
  multiplier. Two helpers of the test file build the variants,
  `with_command_delay` and `tracker_at`, with no new name in the package.
  Under K6's weights all six of its flight assertions go red.
- **The mutants.** 18 of 18 on the model's driver and 11 of 11 on the
  page's turn red. No pin survives.
- **K3's grounds are stale, and the ruling stands.** Under B the tracker
  settles at the INS's multiplier and at the air data's. The IMU's
  multiplier is still the one built, as the fastest sensor the tracker
  reads. The user has been told and has not ruled again.
- **The prose follows.** The coordinator rewrote the fourteen sentences
  the agent flagged. One is a claim and not a number: the kink in the
  tour's altitude near 66 s is read as the cascade's own, since its climb
  in the page's first figure has it at the same point. The agent measured
  a sink of 0.47 m after the handover at 65.2 s, against 0.95 m under K6's
  weights. The cold review should check that reading.
- **The companion's figures** on the new design are the report's section
  6, each beside what `../../companions/longitudinal_aircraft.md` section
  4 quotes today.

## 5. The handover

Written on 2026-12-01, with the coordinating session at about 370k tokens
of its context.

- **The state.** Nothing of the increment has landed. The real tree holds
  this file, the two reports and the work order's bullets, as `772b4fde`
  and this commit. The whole increment is the worktree
  `/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4`, detached at
  `9b33047a`, uncommitted, and its `git diff` is
  `tutorial_4_probes/prototype.patch` beside it, 9 files, +1009 −313. A
  copy is `prototype_tutorial_tracker.patch` beside this file, and
  `git apply --check` passes on the real tree at `e8bc8f7e`. It touches
  `examples/` and `docs/` only. The docs build was green in the worktree
  after the last prose edit, and the examples' runner read 337 of 337
  before it, with no file it reads changed since.
- **Every ruling is here.** K1 to K13 above. Section 3 lists the page's
  readings the user has not ruled. Only one needs a decision: the refusal
  in the page's closing check. The page's last section still holds two
  paragraphs marked `PROSE:`, which wait for it. The coordinator
  recommends the check with `RedstoneExamples.TRACKER` and one sentence
  on an enum belonging to its module, with no refusal shown.
- **The division of the work** was never confirmed in words. The user
  read the coordinator's prose plans three times and did not object.
- **What is left, in order.**
  1. The user's rulings on section 3, then the page's closing section.
  2. The record: this file takes the shape built, the pins with their
     mutants and the cold review's charter, from the four agents'
     reports, `report_*.md` in `tutorial_4_probes/`,
     `tutorial_4_page_probes/` and `tutorial_4_retune_probes/`.
  3. The docs commit: the roadmap's amendments, which are the exception
     to R19 by K2, R26's reach, the retired open decision and a line on
     K11 under the risks; `../../companions/longitudinal_aircraft.md`
     section 4, rewritten for chapter 9's model with the new excursions,
     the margins of the design study and the factor of 1.9;
     `../../companions/examples_inventory.md` section 3;
     `../../code_map.md`'s entries for the examples; and the stage on the
     bullet of `../../pending.md`.
  4. The patch applied to the real tree, the examples' runner and the
     docs build there, and the commit. Another session lands two fixes
     under `src/` on the same tree, by K13: list the peers and check `ps`
     before any run there.
  5. One cold review, its fixes and the delta check. Then the user's diff
     and the push.
  6. A bullet in `RedstoneInspector.jl/design/pending.md`: its fixture
     script imports `closed_loop`, which is gone.
  7. The scratch: what the record cites from the probes folders is
     committed here first. Then the worktrees `tutorial_4`,
     `tutorial_4_inv` and `tutorial_4_inv2` go, with their probes
     folders. The reports' probes are already committed.
- **Agents.** None is running. The two prototypers, the retune agent and
  the two investigators answer only the session that launched them.
- **Read, in this order.** `AGENTS.md`; `../../rules/increment_rules.md`,
  whole; `../roadmap_tutorial.md`, whole; this file; the two reports'
  first sections; and `../../rules/code_rules.md`, whole, before the
  patch lands.
