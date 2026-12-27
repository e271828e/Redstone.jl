# Pending

What `src/` and `test/` still owe the design, the release work the spec
does not ask for, and the questions the design leaves open, in two lists:
the work order, and the items with no order. Every item here is known and
recorded; none is abandoned. `check_refs.jl` and `check_rows.jl` read this
file, so every `§N` and `D-nnn` below resolves or the tools go red.

## The work order

The bullets stand in working order, the first one next. The first release
is an item of the list, and the items after it are ordered too. Where an
item changes what the spec says, the spec edit is part of the item.

- **The frame's removal** (D-572 to D-585). `Δt_frame` is gone, and the loop runs by
  steps. The clock's limit, pacing and the removal are done. The inspector's update is left,
  in `RedstoneInspector.jl`, for the descriptor's format 6.0. The two repositories are pushed
  together. The parts and their state are in `design/increments/roadmap_frame_removal.md`,
  what the inspector owes is item 25 of
  `design/increments/20261226_frame_removal/notes_frame_removal.md`, and the removal's record
  is `design/increments/20261227_step_loop/notes_step_loop.md`.
- **An estimate of an adaptive run's first step** (§10.2, D-452, D-460, D-461).
  `init!` leaves the first proposal infinite, so the first attempt takes what
  `h_max` allows. Hairer's rule, from two evaluations inside the proposal, is to size
  it. It replaces the floor start of
  `design/increments/20261222_floor_start/notes_floor_start.md`. Stage reached: ruled
  and prototyped on 2026-12-23, then withdrawn the same day to wait for the loop of
  steps (D-577). The notes, the probes and the patch are in the folder
  `20261223_starting_estimate` at `f098380d^`, and the log entry is in `67464f3a`. They
  are to be read again against that loop. At rest the estimate takes the longest step
  allowed, which the required `h_max` keeps finite. `BS3`'s root moves from `cbrt` to a
  power in the same item, so its figures change once.
- **What a shortened step teaches the controller** (§10.2, D-460, D-461). The loop
  shortens a proposed step to meet a due instant or a bound, or cuts it at `t_end` or
  at a `land_at` instant (D-579), and `BS3`'s controller
  reads the small error at face value. It then proposes too little for the steps that
  follow. An accepted shortened step is to scale its error to the proposed length and
  leave the controller as if that step had been taken. On one oscillator with a tick
  every 0.1 s that takes 946 attempts for 1365. Not started. The ruling is in
  `design/increments/20261226_frame_removal/notes_frame_removal.md`. How to build it,
  what it moves and what it is worth are in
  `design/increments/20261226_shortened_step/notes_shortened_step.md`.
- **Dormand–Prince 5(4)** (§10.2, §10.4, D-018, D-461, D-534). `DP5`, a
  second adaptive backend for offline studies of smooth models, with its
  own dense output and a step controller it shares with `BS3`. It builds on
  the two bullets above. Not started. The rulings so far are
  `design/increments/20261222_dp5/notes_dp5.md`.
- **Where a paced run's loop runs** (§12.2, §12.6). Beside 6 busy processes
  a loop called through `Threads.@spawn` started 14% of its steps late, and
  one called from the root task 0.4%. Julia gives the root task a thread of
  its own pool, and `Threads.@spawn` puts the loop among the device tasks. On
  a quiet machine no clear difference was seen. The example of §12.6 spawns a
  paced run that way, and the user guide owes the same pattern. Not started.
  First `Threads.@spawn :interactive` is measured, with one interactive thread
  and with two. The ruling follows, on what §12.2 says and what the example
  shows. The figures are section 6 of
  `design/reports/20261222_lateness_campaign/report.md`.
- **The tutorial and the README.** The tutorial builds the longitudinal
  aircraft from scratch in nine chapters, in an arc of six increments.
  Stage reached: increments 1, 1b and 2 are pushed. Increment 3's pages,
  chapters 4 to 8, are committed as `974a49ae`, reviewed cold, fixed as
  `6888b2c6` and `70a37f93`, and pushed, and its record is
  `design/increments/20261130_tutorial_chapters/notes_tutorial_chapters.md`.
  Increment 4, the tracker, is committed as `847a50ae`, reviewed cold,
  fixed as `4abf785c` and pushed, and its record, with the rulings K1 to
  K21, is
  `design/increments/20261201_tutorial_tracker/notes_tutorial_tracker.md`.
  The user's second review pass comes before increment 5. The user reads
  each chapter closely and runs every block by hand, the notes are
  discussed, and the chapter is edited where they call for it. Stage
  reached: the Introduction and chapters 1 to 3 are closed, with the
  inspector and the deployment brought into the first two by R39 to R43 of
  the roadmap and chapters 1 to 3 closed on their own ends by R44, and
  the baseline stands at `d1050b7d`. The agent also read each of the
  three critically at the user's request, chapters 1 and 2 in a
  reopening, and its findings are applied. Chapter 4 is next. The
  inspector's
  v0.1.8 hosts the six models and their images, which the user approved
  on 2026-12-10, so each later chapter of R39 takes its image and link
  with its passage. The workflow and the rulings are in
  `design/increments/20261209_tutorial_review/notes_tutorial_review.md`,
  and the friction found goes to the list of
  `design/increments/roadmap_api_audit.md`.
  Increment 5, the closing, is left.
  The plan, the arc's rulings, the open decisions and the rules for the
  pages are `design/increments/roadmap_tutorial.md`; the increments'
  records are
  `design/increments/20261118_tutorial_example/notes_tutorial_example.md`,
  `design/increments/20261127_tutorial_rates/notes_tutorial_rates.md`
  and
  `design/increments/20261119_tutorial_pages/notes_tutorial_pages.md`. The
  README keeps its quick start, shows three of the chapters condensed with
  the plot and the diagram, and links to the tutorial; the interactive part
  is the binding's few lines until the live inspector gives a recording.
- **The API audit.** The API is reviewed as a whole before the release: the
  friction review first, then the exported-name audit, then the friction
  review's pass over the diagnostic messages, which waits for the names.
  Until the second runs the module exports nothing (D-226). It decides the
  export list, the extension-only surface, the operator side's packaging
  and the boundary cases. The scope and the
  items are `design/increments/roadmap_api_audit.md`.
- **The API docstrings' two later passes**, under
  `design/rules/docstring_rules.md`. An unexported name's docstring follows
  the comment rules of `design/rules/code_rules.md`.
  - The examples pass gives each docstring that earns one a `jldoctest`
    block under rules 35 to 46. The rules were settled on 2026-12-15, ahead
    of the order, and the pilot is done. Eight blocks exist, on
    `Group`'s constructor (D-473), `signal`, `set`, `get_state`,
    `AbstractComponent`, `Fn`, `SumJunction` and `input_passthrough`, whose
    block calls `output_passthrough` too. The rest of the pass is next. One
    question is open from the pilot: `AbstractComponent`'s block fits rule
    45's ten prompts only with every store and port bare, so it shows no
    named one. The order placed the pass after the tutorial and the
    exported-name audit, since a block written earlier imports every name
    it uses. After the audit each block drops the imports the exports make
    redundant, which `design/increments/roadmap_api_audit.md` lists among
    what waits on it.
  - The signature-and-link pass follows the audit's renames, since a rename
    costs a signature line and the Documenter build catches a stale link.
- **A tool that counts what other packages discard** (§9.7, D-289). It loads
  each package of a fixed list beside Redstone in a fresh process and counts the
  compiled functions that Redstone loses. It lives in `design/tools` and runs
  before each release, since packages change and the suite's stand-ins cover only
  the kinds of loss already seen. The probes `real.jl` and `final_count.sh` of
  `design/increments/20261225_precompile_invalidation/` do it today, tied to
  scratch folders. The item picks the list. Not started.
- **The first release.** Registration in General, the tag, the inspector's
  registration, and the announcement, in that order. Registration is quiet and the announcement
  is the public moment, so the announcement waits for everything above.
- **The inspector, stages 2 to 4**: the bridge, an ordinary device serving
  the handle over a socket; the live inspector, values on the diagram; and
  the cockpit, panels over the bridge. What the spec owes, each ruled when
  its stage reaches it: the handle's control verbs and the log-tail view,
  and §11.6's front-end passages checked against the bridge's ruled design,
  its binding and its exit, since a closed tab ends no bridge loop (stage
  2); and a ruling on how §11.7's client half spells a panel, as a
  description, and on §11.7's "assembly panels compose children by path",
  a constraint on that half with no entry (stage 4). `pending` is withdrawn
  (D-546), so stage 2 also owes the read that tells the bridge the loop has
  taken its writes. A candidate acknowledgement is
  among stage 2's pending questions in
  `RedstoneInspector.jl/design/initial_design.md`.
- **The user guide and the API reference.** The reference is the Documenter
  build under `docs/`, deployed from master and already live over the
  current docstrings. The guide grows from the tutorial and the companions.
  It owes a recipe for checking that a user's component allocates nothing,
  neutral on the tool: bind a phase body to a name and read a plain call
  on it, interpolated with `$` under BenchmarkTools. It says why a bare
  stage call is not what to read, since `@allocated` reads 0 on a stage
  that allocates only its result, and why a field read inside the
  expression reads bytes on a clean body. The tutorial does not carry it.
  The readings are in item 3 of
  `design/increments/roadmap_test_suite.md`.
  It also owes the rule that calls on one simulation do not overlap (§12.6,
  D-532), beside a run spawned on its own task and stopped from another. It
  says to wait for that run, with `wait(task)`, before reading it. The
  docstring of `Simulation` carries the rule until then.
  It owes a note for device authors on what the framework cannot enforce on
  code that shares the loop's process (§11.6, §12.2): to reach a safepoint
  often, since a device's longest stretch without one is added to every
  collection pause, to allocate little, to yield when threads are few, and
  to take on one task at a time. The ruling and its evidence are in
  `design/increments/20261217_pooled_snapshots/notes_pooled_snapshots.md`,
  section 3.
  It owes a recipe for reading a flight between its boundaries, since the framework samples
  nothing there. Interpolate the columns that `series` returns with an interpolation package,
  by a cubic spline for `BS3` and a quintic one for Dormand–Prince. Split at jumps, and read a
  held signal as it is. The schedule gives the ticks and the trace the input changes. Event
  firings are not recorded, so the model publishes something that shows them, such as a mode.
  The evidence is in `design/increments/20261227_step_loop/probes/interpolation/`.
  It owes two notes on the loop of steps, whose rulings are items 12 and 17 of
  `design/increments/20261226_frame_removal/notes_frame_removal.md`. A
  hardware-in-the-loop run sets `lead = 0` and sizes its step for the loop's
  bandwidth, since the time between two waits sets the phase error. A paced run or
  one with devices chooses `h_max` by how long an input may wait, since none lands
  until a step ends.

## Unordered

Items with no order among them. Nothing prevents any of them before the
first release, but each is low priority, additive, and lands without
breaking user code, and each may benefit from user feedback first.

- **Diagnostic records allocate** (§11.8, D-317). A report copies its
  writer's ring, so a diagnostic reported at every step allocates a record a
  step. The budgets and the floor no longer do so, since they report once per
  episode (D-583). What is left is a writer whose every batch is at fault. The log
  also keeps the records of each boundary that has any on the heap, in
  `RunLog`'s `noisy`, the pattern that lengthened the trace's pauses (D-543).
  Only a run already degraded pays it, and a cure touches §11.8's design, so
  its cost in a paced run is measured first. The finding on `StepFloor` is in
  item 3 of `design/increments/roadmap_test_suite.md`.
- **The lateness figures on Linux** (§9.8, §10.7). Nothing was measured
  there, and the user has no Linux machine. The release notes claim no figure
  for Linux until a quiet host runs the tree of
  `design/reports/20261211_publication_garbage/report.md` against the tip.
- **The NLopt fallback** (§14.8, H 4.5): `NLoptBackend(:LN_BOBYQA)` as a
  package extension, the squared and normalized objective at `stopval = 1`,
  and the nominal-activation loop it would run on.
- **Log and trace persistence.** The in-memory artifacts are settled (§11.2,
  §11.5) and nothing on-disk is. These questions wait for real users:
  - the HDF5 export scope, the whole snapshot log or selected subtrees;
  - the trace file format, which doubles as the reproducibility carrier and
    whose positions the replay pointers name (§13.4);
  - what a loaded trace is in memory, and whether replay reads it packed.
    `trace(sim)` decodes the run's bytes into heap records of about six
    times their size, and `replay!` builds a converted record for every
    batch (§11.5, D-543). It also builds a whole `Writer` for each recorded
    schema, in `_compile_feed` (`src/sim.jl`). A replayed record is loaded into
    that writer's taken batch, but nothing stages into its pending one, so the
    question includes what a replayed writer is;
  - whether the trace header holds the build-free half of the `Deployment`,
    a D-254 question. It now holds the whole, and through it the `Build`
    with the component instances, which the deployment's `==` excludes, so
    replay never compares it;
  - the bullet of `flight_case_studies.md` section 1 on the flat vector,
    reworded: it names OrdinaryDiffEq, which §10.2 dropped, and HDF5 logging
    among its users.
- **The operator interrupt on Julia 1.15** (§12.4, D-132, D-394). Julia
  master delivers Ctrl-C as a cancellation, not an `InterruptException`, so
  the mechanism of §12.4 stops working there while its contract can stay.
  The 1.14 branch reverted that work (JuliaLang/julia#64651), and
  1.14.0-beta2 delivers Ctrl-C as 1.13 does:
  `design/reports/20261201_ctrlc_julia_114_beta2/report.md`. The break and a
  candidate design are `design/reports/20261016_ctrlc_julia_114/report.md`,
  which predates master's severities, its check that unwinds to a
  cancellation point, and its shielded `disable_sigint`. It is taken up
  when 1.15 branches or its cancellation names become public
  (JuliaLang/julia#64025), whichever comes first. The build tests for an
  `InterruptException` too, outside §12.4 and outside both reports, and
  the item covers those sites: `_passes_frame` and the guard of
  `_value_spelling` in `src/declare.jl` (§13.2). It also covers two bare
  `catch` blocks that take an interrupt for a failed conversion or lookup, in
  the compilation of a replayed record (`src/trace.jl`) and in `_constant`
  (`src/descriptor.jl`).
  In `src/devices.jl` and `src/sim.jl`, `rg 'sigatomic|InterruptException'`
  finds the masks that go. Among them are those that run a device's hook once
  (`_run_hook`, `_shutdown!`, `_unblock!`, `_tail!`). Two gaps are left to this
  item. A Ctrl-C that lands as a device's task ends (`_wrap`) can be lost where
  device tasks share thread 1, as under `-t 1,0`, and the run goes on until a
  second press or its end. A request that stays set cannot be lost so. And a
  logging backend that hangs on the warning of a failed `init!` (`_log_failure`)
  or on the residue (`_present_residue`) takes several fast presses to leave.
  Unmasking the log alone is no cure. Julia's logging catches the interrupt
  itself, and the stop it asked for is lost.
  It covers a staging cell's busy span too, which a forced interrupt leaves
  busy for good (§11.4, D-545).
  No interrupt handling is added before then, since the new delivery replaces
  it all.
- **An implicit method for stiff models** (§7.2, §10.2, §14.10, D-017, D-266,
  D-461). Open, and it waits for a model that needs it. A prototype shows
  that the step protocol suffices, and that the `Dual` sweep gives the
  Jacobian except through a declared stop-gradient. Under frequent ticks it
  beats RK4 only at high fast rates. The analysis, the prototype and the open
  questions are `design/reports/20261216_implicit_methods/report.md`. The
  move it needed first, the stepper onto the `Model`, is done (D-534).
- **A component backed by an external library, demonstrated** (§8.2,
  §14.10, D-266). The FFI door of §8.2 is designed and has never been
  exercised. Add to the examples package the twin of one discrete
  controller behind the same contract, its stage bodies calling a C or Rust
  library through `@ccall`, with a test that compares the two on one input
  trace within a tolerance. The external code takes its state in and
  returns it, since a stage mutates nothing (§4.1). It answers how the
  build's checks treat a stage whose body is a foreign call, whether the
  wrapper steps without allocating, and what trim and linearization need
  from it, pinned inputs or a local derivative rule. The Simulink
  explainer's page describes the workflow as not built until this lands.

- **A timer of 1 ms for a paced run on Windows** (§10.7, D-576). By default `sleep` on a
  Windows PC overshot by more than 4 ms at every call, and by up to 15.5 ms, so the 4 ms of
  `margin` do not cover a wait there. After `timeBeginPeriod(1)` the worst was 2.76 ms. A
  Windows runner gave 17 and 3.04 ms. A paced run is to make that request as it starts and
  release it on every way out. It lands before the push of D-576, whose docs hold only with
  it. Windows 11 accepted the request and ignored it while the terminal's window was
  minimized, so a second call has to opt the process out of that. Not started. First that
  call is checked on the PC. The script is
  `oversleep_ci.jl` in `design/increments/20261227_pacing/probes/`, with the outputs
  `oversleep_ci.out` and `oversleep_pc.out`.
- **How late a wait ends** (§10.7). The pacer's record does not show it. The deadline is
  booked before the wait, `waited` mixes the lateness in, and `overruns` moves only where it
  reaches the next step's deadline. So nobody can tell from a run that its `margin` is too small.
  Not started, and it needs a ruling on what the record gains.
- **A cheaper quiet publication** (§11.2, §11.8). Each writer's status holds two sets of
  counts, a counter per kind in each, and every publication copies and compares them with
  nothing to report. One more kind took about 15 ns a step of a light model. The loop
  could skip the counts where nothing was reported. Not started, and it needs its own
  design and measurement. The figures are in
  `design/increments/20261226_abandoned_device/notes_abandoned_device.md`.

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's. The ruling lands by the route its change takes
(`design/rules/increment_rules.md`), and the bullet retires with it.
