# Notes: the tutorial's increment 4, the tracker

Increment 4 of `../roadmap_tutorial.md`: chapter 9's model, which replaces
`closed_loop`, with its testset, the companion's numbers and its page. This
file takes each ruling as it is made, with its reason, and becomes the
increment's record once the prototype is settled. Sections 1 to 5 tell the
work as it went, with every ruling in section 2. Sections 6 to 12 are the
record: the shape built, the measurements, the pins, the friction, the
bookkeeping, what is out of scope and the cold review's charter.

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

**K14. The page's closing check shows no refusal.** It flies the climb
under the tracker on the shipped model with `RedstoneExamples.TRACKER`, and
one sentence says that an enum belongs to the module that declares it. The
user ruled it on 2026-12-01, after reading the built page. The page as
built first passed its own `TRACKER`, which the shipped model refuses as
`ConditionResolution`, and explained the refusal. Row 9 of the arc names no
mistake. The two `FlightMode` types exist only because the page builds by
hand what the package ships, so the trap is the tutorial's method and not
the framework's. The refusal names both types and needs no page to decode
it. The section then closes as chapters 4 to 8 do. Rejected:
- The refusal shown, by rule 23, for the reader who typed the page and
  then imports the package into the same session.
- An export of the enum from `RedstoneExamples`, which the user asked
  about. An export decides which names `using` brings in, and the check
  fails on which type a name denotes. The page's own `@enum` shadows an
  exported one without a word, on Julia 1.13.3
  (`probes/export_enum.jl`). It would also be four exported names in a
  module that exports nothing until the audit (D-226).
- The page importing the package's enum and defining none. It leaves one
  type and no trap. The reader then never writes the `@enum` line, which
  is where R9's enum and the wire names such as `"select_δe/TRACKER"` come
  from, and the first block would import something of this chapter's own,
  against rule 9.

**K15. The closing import lists the enum's instances.** It reads
`import RedstoneExamples: flight_modes, manual, MANUAL, CASCADE, TRACKER`.
The package exports nothing, so a reader who starts from the two-name
import has a model whose `mode` they cannot write. The user ruled it with
K14. It reads R30's "names its own end" as the end and the values its root
inputs take, and goes to the roadmap with the record's docs commit.

**K16. The page's other readings stand as built.** The second
prototyper's, of section 3: the file `tracker.md` under the title "A
second controller"; `K_fbk` alone printed, since the three gains print as
one line of 400 characters; `ControlSystemsBase` and `StaticArrays` in the
docs environment, since rule 14 has the page write `lqr_gains` whole; the
tracker's elevator noise shown, since the tour's figure shows it in any
case; two figures, the climb and the tour, with no zoom on a handover;
a climb per controller beside the first prototyper's tour; and the check
against the package on the tracker's climb, since the tour's writes carry
the page's instances. The coordinator told the user they stand unless
objected to, and the user ruled K14 without objecting.

**K17. K3 stands on new grounds.** Under K12's design the tracker settles
at the INS's multiplier and at the air data's, so the two rejections of K3
no longer hold as written. The IMU's multiplier stays as the fastest
sensor the tracker reads. The user was told twice and let it stand.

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

## 6. What the worktree builds

The record starts here. A second coordinating session wrote it from the
four agents' reports, which are `probes/report_*.md` in this folder. It
verified no figure. It checked that the patch equals the worktree's diff
and read the two mutant drivers' outputs. The patch is
`prototype_tutorial_tracker.patch` beside this file, nine files, +1008
−313.

**The model**, in `examples/src/longitudinal.jl`.

- `closed_loop` and `trimmed` are gone.
- `lqr_gains(linearization; qx, qξ, r)` takes its weights as `NamedTuple`s
  by label. The helper `weights_by_label` orders them by the
  linearization's labels and refuses a set of names other than the
  labels'. The default `qx` is K12's.
- `@enum FlightMode MANUAL CASCADE TRACKER`.
- `mode_selection(solution)` holds a `Select{Float64, FlightMode}` per
  control, a `UnitDelay` per control at the base tick for the command one
  tick old, the `UnitDelay` `latch` at the air data's multiplier, which
  starts at `MANUAL`, and two `Fn{FlightMode, Bool}` that publish
  `cascade_engaged` and `tracker_engaged`.
- `tracker(linearization)` holds the `DiscreteLQRTracker` `lqr` at the
  IMU's multiplier, with `hold`, `tracking`, `Tt = 0.02` and the limits of
  the cascade's innermost loops. Four `Pack`s and one `Unpack` carry its
  vectors, a `Constant` feeds its saturation code, and an
  `Fn{Bool, SVector{2, Bool}}` widens `engaged`. Its trims are the
  linearization's `x₀`, `u₀` and `y₀`. It checks the labels, by K8.
- `flight_modes(solution, linearization; noise_psd)` is the root: `plant`,
  `sensing`, `cascade(standby = true)`, `tracker`, `selection` and
  `actuators`, under the root inputs `h_ref`, `V_ref`, `δe_pilot`,
  `δt_pilot` and `mode`. Both controllers track `selection`'s delayed
  commands. It has no ground and no output face, by K5.
- `manual(solution)` is `cruise`'s condition with the pilot's commands at
  the trim and the mode `MANUAL`.
- `sensing` measures `γ`, by K2: the input `γ`, the children
  `ins/γ_noise` and `ins/γ_meas`, the output `γ_meas`, and
  `sensor_noise_psd.γ = 5.0e-9`. `feedback_wires` has eleven wires.

**The module**, `examples/src/RedstoneExamples.jl`, imports `Fn` and
`Select` and drops `SumJunction`, `Junction`, `Source` and `Step`.

**The testset**, `examples/test/test_longitudinal.jl`. The closed loop's
helper and its six testsets are gone. Chapters 5 to 7 gain `γ`'s pins.
Chapter 9 has eleven testsets of its own and joins two that span chapters
5 to 9. Five helpers serve them and add no name to the package:
`design_loop` and `design_taps`, by K7, `fly_modes`, and K11's
`with_command_delay` and `tracker_at`.

**The page**, `docs/src/tutorial/tracker.md`, "A second controller", with
the sidebar label "9. A second controller, optional". Its sections are the
design point, the gains, the design checked, the tracker, three modes, the
model, the climb under each controller, handing over, and the chapter's
end. Every function of the package it shows is the package's text, checked
by `diff`. `docs/Project.toml` gains `ControlSystemsBase` and
`StaticArrays`, `docs/make.jl` the sidebar's line, and `index.md` two
install lines and the chapter's line. `autopilot.md` gains `γ` in its
constant, its `sensing`, its wires and its `quiet` densities, and three
sentences follow. `engage.md` changes one sentence, "ten wires" to eleven.
Chapters 4, 7 and 8 need no edit.

**The gates in the worktree**, on Julia 1.13.3 with `--startup-file=no`.
The examples' runner reads 337 of 337 in 46.4 s. The whole site builds
green, with Documenter's skipped deployment as its one warning, and every
page's check against the package prints `true`. The page adds about 25 s
to the build. The testset pins that the model's phase bodies allocate
nothing and that it builds under both activations.

## 7. The measurements

All on K12's design with the noise on, unless a row says otherwise, at
the pages' deployment, `Δt_frame = 1//400` and `Δt_base = 1//200`. The
step is 50 m of altitude at 5 s.

| Figure | Value |
|---|---|
| Rest at the trim, noise off, 60 s: `MANUAL`, `CASCADE`, `TRACKER` | 9.2e-9, 2.5e-10, 2.1e-10 m |
| Design against the continuous loop's eigenvalues | 1.9e-14 |
| The eigenvalues | −6.7117 ± 3.4808i, −2.9693, −0.2027 ± 0.0946i, −0.1166 ± 0.0882i |
| DC gain from the references to `(h, V)` | the identity |
| `K_fbk`, row `δe` | 0.0098854, −1.4266126, −1.9226669, −0.4326237, −0.0181087 |
| `K_fbk`, row `δt` | 0.1004478, 0.1305915, −0.0335987, −0.0021386, 0.0150383 |
| Step under the cascade: peak, within 1 m, late `h` and `V`, `V` excursion | 1050.063 m, 24.37 s after the step, 0.0795 m and 0.0235 m/s, 3.899 m/s |
| Step under the tracker, the same figures | 1052.642 m, 31.1 s, 0.0512 m and 0.0077 m/s, 1.321 m/s, a dip |
| Standby tracker behind the cascade's step: peak, back under 0.1 | 0.527 rad at 5.01 s, at 5.05 s |
| Standby tracker over [15, 60): `δe`, `δt` | 0.0112, 0.0172 |
| Standby cascade over [15, 60): `q_ctl`, `V_ctl` | 0.0108, 0.0168 |
| Tour, the latch's instants | 30.2, 65.2, 120.2, 150.2, 180.2 s |
| Tour, jump at 30.2 s, pilot to cascade: `δe`, `δt` | 6.28e-4, 1.059e-2 |
| Tour, jump at 65.2 s, cascade to tracker in the climb | 2.540e-3, 2.032e-2 |
| Tour, jump at 120.2 s, tracker to cascade | 2.775e-3, 7.068e-3 |
| Tour, jump at 150.2 s, cascade to tracker | 5.821e-3, 8.380e-3 |
| Tour, jump at 180.2 s, tracker to pilot | 1.871e-3, 4.193e-3 |
| Elevator behind its actuator, largest change between two snapshots in the 0.1 s after each handover | 6.35e-4 |
| Largest change between snapshots, tracker in [115, 120): command, surface | 1.035e-2, 4.36e-4 |
| The same under the cascade in [145, 150) | 2.443e-3, 1.26e-4 |
| Step with 20 ms of command delay: last snapshot off by 1 m, late `h`, elevator swing in [90, 120) | 36.050 s, 0.0513 m, 0.0125 rad |
| Step with the tracker at the INS's multiplier, the same figures | 36.110 s, 0.0489 m, 0.0116 rad |
| The same two variants under K6's weights | off by 1 m to the end, swings of 0.356 and 0.311 rad |
| `γ`'s noise per sample at the INS's ticks | 0.0005023 rad |

K12's design settles the step with 20, 40, 60 and 80 ms of command delay
and with the tracker at the air data's multiplier. K6's weights settle
with 5 ms and cycle at 10. These margins rest on one noise seed and on the
50 m step. The design study covers 50, 100 and 200 m.

The companion's figures on the new model, each beside what
`../../companions/longitudinal_aircraft.md` section 4 quoted for
`closed_loop`, are section 6 of `probes/report_retune.md`.

## 8. The pins

All in `examples/test/test_longitudinal.jl`. Two drivers ran each mutant
alone on a copy of the worktree, on K12's design: `probes/mutants.py`, 18
of 18 red, and `probes/mutants_page.py`, 11 of 11 red. Their outputs
beside them list the testsets each mutant turns red.

| Testset | What it pins | Mutants that turn it red |
|---|---|---|
| `lqr_gains` by name | three entries of the gains, `K_fbk` whole to 1e-6, the gains of a permuted tap set, a free keyword order, three `ArgumentError`s, `tracker`'s refusal of a permuted tap set | weights by position, the name check removed, the label check removed, `K_int` negated, a weight of `qx` or `r` changed |
| The continuous loop | seven eigenvalues to 1e-3, design against achieved ≤ 1e-9, `ẋ₀` ≤ 1e-9, the DC gain | `K_int` negated, a weight changed |
| Rest under the three modes | ≤ 1e-6 m in 60 s | `x_trim` off by 1 m, `flight_modes` dropping `noise_psd` |
| The bypassed delays | one `AlgebraicCycle` of seven members | none run; the class is unpinned, by K13 |
| The 50 m step | the tracker's peak, its last snapshot off by 1 m, its late errors and its airspeed excursion, and the cascade's peak, time and excursion | the tracker at the INS's multiplier, `Tt` of 2 s or 5 ms, the tracker always engaged, the flags swapped, the selects swapped, the latch at the default or the INS's multiplier, `γ`'s seed shared, a gain of the cascade, the elevator's lag slowed, a weight changed |
| K11's robustness | the two variants' schedules, and for each the last snapshot off by 1 m, the late altitude and the elevator's swing | K6's weights, which turn all six flight assertions red; `Tt`, the flags, the selects, a weight |
| The standby | the gaps of each controller behind the other and behind the pilot, and the peak's window | the tracker always engaged, `Tt`, the flags, the selects, the tracker at the INS's multiplier, a gain of the cascade |
| The latch's timing | each staged mode lands at the latch's next tick but one, and the selects pass the command it names | the latch at the default or the INS's multiplier, the selects swapped |
| The handovers | ten jumps of the tour within their tolerances, every jump bounded, the surface ≤ 1.0e-3 | 22 of the 29 mutants, the tracker reading the plant's `γ` or `θ` among them |
| The jitter | the four largest changes of section 7 | K6's weights, `K_int` negated, the flags, the selects, `γ`'s seed shared, `q_ctl`'s gain, the elevator's lag slowed |
| Chapters 5 to 9, the divisors | no anchor, and each sensor and its controllers at one multiplier | the tracker at the INS's multiplier, the latch moved |
| Chapters 5 to 9, the noise off | each measurement equals the plant's output at its sensor's ticks, `γ` among them | `γ` wired from `θ`, which refuses every model that holds `sensing`; `flight_modes` dropping `noise_psd` |
| Chapter 5, the sensors | `γ`'s deviation per sample, and ten pairwise correlations of five draws | `γ`'s seed shared, `γ`'s or `V`'s density raised |
| Chapter 5, the refusal | sixteen unanchored components named | `γ` wired from `θ` |
| The phase bodies | 0 B on the model's four bodies | none run |

One pin lost its own mutant with the retune. The tracker's jitter, 1.035e-2
at a tolerance of 1e-3, stays green under `qx_γ_weight`, which now moves it
by less than the tolerance. Four others still turn that pin red: K6's
weights, `K_int` negated, `γ`'s seed shared and the selects swapped.

## 9. Friction, for the API audit's friction review

Three items became work of their own.

1. A staged write whose value does not convert is dropped with nothing
   shown. The call was `stage!(sim, "mode" => CASCADE)` with the page's own
   enum on the shipped model. The report is
   `../../reports/20261201_staged_write_dropped/report.md`, and the user
   accepted the refusal, a bullet of `../../pending.md`.
2. `run!` zeroed the diagnostic account of the run it continued. The same
   report found it, and `60d27148` fixes it.
3. A cycle through `Select` is classed `:artificial`. The call was
   `build(Group(flight_modes(…); local_wires = undelayed))`. The report is
   `../../reports/20261201_limit_cycle_and_select_verdict/report.md`,
   finding 2, and the user accepted the cure, a bullet of
   `../../pending.md`.

The rest go to the friction review.

4. `DiscreteLQRTracker` with `hold` and `tracking` takes a flag per
   channel. A group with one `engaged` needs
   `Fn{Bool, SVector{2, Bool}}(engaged -> SVector(engaged, engaged))` and
   `Constant(SVector{2, Int8}(0, 0))`.
5. The tracker's gains must be `SMatrix`es and `lqr` returns a `Matrix`,
   so `lqr_gains` ends on three conversions.
6. A `Group` prints its whole parametric type. A block ending on
   `flight_modes(solution, linearization)` printed about 10 KB. Increment
   3 listed the same.
7. The log thins past 65 536 snapshots and shows only the count. The
   tour's 76 000 frames give 65 537 snapshots, 5 ms apart at both ends and
   2.5 ms apart between.
8. A rate limiter at the base tick behind a slower controller turned
   K6's design into a limit cycle, and nothing warned. The first report's
   finding 1 shows it is the loop's own. This is a trap of modeling and
   not of the API.

Two are Julia's and go nowhere. An enum's instances are names of its
module, so an instance `PID` collides with the imported `Library.PID`.
An enum of `Main` prints as `Main.CASCADE`.

The increment settles the friction item it took up, `lqr_gains`' weights
by position.

## 10. Bookkeeping and what is left

The docs commit, this one:

- this folder, with `prototype_tutorial_tracker.patch` and `probes/`,
  which holds the four agents' reports, both mutant drivers with their
  outputs, and the probes this file names;
- `../roadmap_tutorial.md`, with the exception to R19 by K2, the reach of
  R26 by K3, the open decision K1 retires, a line on K11 under the risks,
  and the amendment of R30 if the closing import is ruled so;
- `../../companions/longitudinal_aircraft.md` section 4, rewritten for
  chapter 9's model, with K12's excursions, the margins of the design
  study and the factor of 1.9;
- `../../companions/examples_inventory.md` section 3;
- `../roadmap_api_audit.md`'s index of friction sources;
- the stage on the bullet of `../../pending.md`.

In `probes/` the first prototyper's two reports are `report_model_1.md`
and `report_model_2.md`, the second's `report_page_1.md` and
`report_page_2.md`, and the retune's `report_retune.md`. The drivers,
`scenarios.jl` and `common.jl` are the retune's copies, and
`export_enum.jl` is K14's probe. Sections 1 to 5 cite the same files by
their names in the scratch folders.

`../../code_map.md` maps `src/` and `test/` alone and names no example, so
it does not change, where section 5 listed it.

Left, in order:

1. **The increment's commit.** The patch applied to the real tree with
   `git apply`, then the examples' runner and the docs build there.
   Nothing under `src/` or `test/` changes, so the main gate does not run.
   A second session lands K13's fixes on the same tree: list the peers,
   check `ps` for its `julia`, and stage explicit paths only.
2. **One cold review**, section 12, its fixes as one commit, and the
   reviewer's check of the delta.
3. **The user's diff of the arc, then the push.**
4. **The inspector's bullet.** `RedstoneInspector.jl/design/pending.md`
   gains one: its fixture script imports `closed_loop`.
5. **The scratch.** The worktrees `tutorial_4`, `tutorial_4_inv` and
   `tutorial_4_inv2` go, with their five probes folders.

## 11. Out of scope

- The classifier's cure and the refusal at `stage!`, by K13. The pin on
  the class of chapter 9's bypassed cycle,
  `../../reports/20261201_limit_cycle_and_select_verdict/probes/g04_red_test_examples.diff`,
  lands with whichever of the cure and this increment comes second.
- A filter or an estimator between the sensors and the tracker's gains.
  The page says the design has none.
- The margins of K11 on other seeds and on steps of 100 and 200 m, which
  the testset does not pin.
- The compile latency of the model, not measured.
- The inspector's fixtures, which change at its next pin bump.
- The cumulative closing imports of chapters 1 to 3, which R30 leaves.
- The friction items 4 to 8 of section 9: the friction review.
- The README and the cold agent's test: the roadmap's increment 5.

## 12. The cold review

One independent high-tier agent over the whole increment, with an open
mind, its probes outside the tree. An empty review is acceptable.

- **The gates.** The examples' runner and the docs build, on the Julia
  floor `Project.toml` declares.
- **The model against its rulings.** `examples/src/longitudinal.jl`
  against K1 to K5, K8, K9 and K12, against
  `../../rules/code_rules.md`, and its docstrings against what the code
  does.
- **The page against its rules.** `tracker.md` against the roadmap's row
  9, R2, R8, R9, R19 with K2's exception, R24, R30 to R34 and the rules
  for the pages. The reviewer reads as the reader the roadmap names and
  reports what that reader could not follow. The prose is the
  coordinators' and had no second reader.
- **K2's edits.** The sentences of `autopilot.md` and `engage.md` that
  changed, and that none promises chapter 9, by rule 21.
- **The numbers.** Each number in the prose against the page's built
  output and against its pin in section 8.
- **The claims about the framework.** What `Select` passes for an enum,
  the latch's timing, what a standby controller tracks, what `tracker`
  refuses, and that the tour's log is thinned where the page reads it.
- **The control.** `lqr_gains` against
  `../../companions/lqr_tracker.md` sections 2 and 3; the augmented
  system of the eigenvalue check; the DC gain; K12's margins against the
  design study; the claim that each elevator entry of `K_fbk` exceeds the
  cascade's gain on the same measurement; and the claim that a standby
  controller matches the command's value and not its slope.
- **One reading flagged.** The page reads the kink in the tour's altitude
  near 66 s as the cascade's own. The retune's agent measured a sink of
  0.47 m after the handover at 65.2 s (`probes/p04_tour_kink.out`).
- **The companion.** Section 4 of
  `../../companions/longitudinal_aircraft.md` against section 6 of
  `probes/report_retune.md`.
- **The mutants.** Those of section 8 first, then its own, each reverted
  alone on a scratch copy.
- **The links.** The companions' GitHub anchors against the headings they
  name, and the glossary's anchors.
- **Acceptable without a fix.** The `§` inside a message printed whole;
  the unpinned class of the bypassed cycle, by K13; the phase bodies' pin
  without a mutant; and K11's testset on one seed.

## 13. The cold review and its rulings

One fresh high-tier agent reviewed `782b18fd` and `847a50ae` on
2026-12-01, in a worktree of its own at the second. Its report, with its
answer to one follow-up, is `probes/report_review.md`, and its scripts,
outputs and notes are `probes/review/`.

**Its gates.** The examples' runner read 337 of 337 and the docs build was
green, on Julia 1.13.3. Every page's check against the package printed
`true`, and the battery's four checks passed.

**Its mutants.** Ten, each alone on a scratch copy, all red: seven of its
own on the feedforward, the tracker's two limits, the delayed command's
start, the latch's start and the two `engaged` flags, and three of
section 8's. None survived. One was red for the wrong testset, which is
F1.

**Its findings**, with what became of each.

| Finding | Outcome |
|---|---|
| F1. The page said the unit DC gain checks the feedforward. The integrators give it whatever `K_fwd` is | K18 |
| F2. Six colons as connectors in `tracker.md`, against rule 3 | each sentence split |
| F3. No link at the first mention of tick, log and snapshot, against rule 19 | linked |
| F4. A local `t` holds a simulation in the test file, against the naming rule | the four assertions name `by_tracker` |
| W1. The opening said the chapter ends with the climbs | it names the tour too |
| W2. The kink near 66 s is the cascade's own, as section 12 flagged, but the sentence put the handover after it | reworded: the tracker is in command from 65.2 s |
| W3. "Larger than the cascade's gains" invites a comparison with one `Kp` | reworded: per unit of a measurement, against the cascade's chain of loops |
| W4. "The shorter formula" names a formula the page does not show | "the usual formula for the feedforward" |
| W5. The companion gave two gain margins for three cases | infinite, 31.3 dB and 19.6 dB, each with its case |
| W6. "The function's first line" refuses, and the check is its second | "opens by refusing" |
| Q1. The 50 m step puts both of the tracker's commands on their limits, and the page does not say so | K19 |
| Q2. The tour's log is thinned, and the page does not say so | K20 |

The reviewer flew the tour with the cascade left in command to settle W2:
the altitude tops at 1036.43 m at 65.44 s either way, and sinks to
1034.17 m under the cascade against 1035.85 m under the tracker
(`probes/review/r01_kink_thin.out`).

**K18. The page checks the feedforward on the integral terms.** The user
ruled it on 2026-12-01. The DC gain stays, credited to the integral
terms. A second block prints `-(closed.A \ closed.B)[6:7, :]`, the
steady-state gain from the references to the two integral states. On the
linear model an exact feedforward alone holds each output on its
reference, so those states settle at zero. The reviewer's probe reads
3.0e-18 as designed, 0.109 with `K_fwd` zeroed, 0.218 with it tripled and
0.101 with `K_fwd = M_22` (`probes/review/r05_q_steady.out`). The testset
pins the block at most 1e-9, with the states' labels. Rejected:
- The rewording alone, which leaves `K_fwd = M_22 + K_fbk M_12` shown
  whole with no evidence on the page.
- A second linearization of the design loop with `K_int` zeroed, the
  reviewer's proposal, which checks the same thing for a block of six
  lines and a paragraph.

**K19. The saturation goes to the companion and not to the page.** At the
step the tracker's elevator command sits at −0.5 rad, where its law asks
for −0.88, and both controllers' throttle commands reach 1
(`probes/review/r03_ranges.out`). The page's climb figure shows `h` and
`V` alone, so it could not say so without a new output, and rule 17 has a
number in the prose shown by the page. Section 4 of
`../../companions/longitudinal_aircraft.md` gains the sentence.

**K20. The page says nothing of the thinned log.** Every window it reads
lies where the snapshots are at full density, by the reviewer's check. It
stays friction item 7 of section 9.

**K21. The coordinator landed the fixes.** Rule 6 of the pipeline has a
fixer agent land them. These are prose, which the division of work gives
the coordinator, three links, a rename over four assertions, and K18's
block and pin. The user accepted the deviation on 2026-12-01.

**The fixes and the delta.** The fixes are `4abf785c`. Before it the
coordinator ran both gates on the real tree: 339 of 339 on the examples'
runner, two more for K18's pin, and a green docs build. The reviewer,
resumed with its context intact, found every finding fixed on that commit
and nothing new. Its gates there read 339 of 339 and a green build. Its
mutant `K_fwd = M_22` and a second, the feedforward's second term with its
sign flipped, each turn K18's pin red, where the DC gain's line stays
green. Its probe `probes/review/r06_limits_when.jl` holds K19's sentence:
the law asks for −0.88 rad at 5.005 s, the elevator command sits on its
limit for about 0.1 s, and the tracker's throttle is at 1 over
`[5.0, 6.4]` s and the cascade's over `[7.3, 9.5]` s.

**The order of K13 is settled.** The peer session lands the classifier's
code after this increment, so the pin on the class of chapter 9's
bypassed cycle comes with its commit.

## 14. The push and the scratch

The user read the arc and pushed it on 2026-12-01, `fe0994ed` at the tip.

`RedstoneInspector.jl/design/pending.md` gained its bullet as `1e6fa1c`
there, unpushed. Its fixture script imports `closed_loop`, and also
`aircraft`, which left the examples with R29.

The scratch is cleared. Before a worktree went, its uncommitted work was
read against what is committed:

- `tutorial_4` held the increment's patch, equal by hash to
  `prototype_tutorial_tracker.patch`.
- `tutorial_4_review` was clean.
- `tutorial_4_inv` held the model's patch as it stood before K8 and K9,
  and the classifier's cure with its red tests, each of which the three
  `g04` patches of
  `../../reports/20261201_limit_cycle_and_select_verdict/probes/` reverse
  cleanly.
- `tutorial_4_inv2` held the model's patch and the two cures of
  `../../reports/20261201_staged_write_dropped/probes/`, which reverse
  cleanly too.

The six probes folders went with them: `tutorial_4_probes`,
`tutorial_4_page_probes`, `tutorial_4_retune_probes`,
`tutorial_4_inv_probes`, `tutorial_4_inv2_probes` and
`tutorial_4_review_probes`. What this record cites from them is `probes/`
here. The page agent's figures of the alternatives it rejected, and every
log, are gone. The peer session's worktrees stay.

