# Pending

What `src/` and `test/` still owe the rulings of the log, the release work, and the questions the
design leaves open, in two lists: the work order, and the items with no order. Every item here is
known and recorded; none is abandoned. `check_refs.jl` and `check_rows.jl` read this file, so every
`§N` and `D-nnn` below resolves or the tools go red.

## The work order

The bullets stand in working order, the first one next. The first release is an item of the list,
and the items after it are ordered too. Where an item changes a ruling or what the design document
explains, those edits are part of the item.

- **The design document, rewritten for a human reader.** The spec became the
  design document on 2027-01-01, and its sections are rewritten one at a time,
  each with a list of what went where. Stage reached: §13.1, §13.2 and
  §13.4 to §13.6 are rewritten, and the web version is live and replaces
  the published PDF. Appendix C is next. The state, the rulings and the steps left are in
  `design/increments/20270101_design_document/notes_design_document.md`.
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
  the baseline stands at `5bdf20be`. The agent also read each of the
  three critically at the user's request, chapters 1 and 2 in a
  reopening, and its findings are applied. Chapters 4 and 5
  are read and discussed, and the user has ruled a retune of the cascade's
  pitch-rate loop and a pitch hold of two loops, which chapter 5 keeps
  (R45 to R48 of the roadmap). The examples package has both, as `c78ec824`,
  and chapter 4's page is written for the user to read. Chapter 5's page is
  next. The inspector owes a release whose hosted pitch hold is the continuous
  loop, for chapter 4's image. The rulings, the plan and the state are the last
  subsection of the notes below. The inspector's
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
- **The first release.** Registration in General, the tag, the inspector's
  registration, and the announcement, in that order. Registration is quiet and the announcement
  is the public moment, so the announcement waits for everything above.
- **The inspector, stages 2 to 4**: the bridge, an ordinary device serving
  the handle over a socket; the live inspector, values on the diagram; and
  the cockpit, panels over the bridge. What the design document owes, each ruled when
  its stage reaches it: the handle's control verbs and the log-tail view,
  and §11.6's front-end passages checked against the bridge's ruled design,
  its binding and its exit, since a closed tab ends no bridge loop (stage
  2); and a ruling on how §11.7's client half spells a panel, as a
  description, and on §11.7's "assembly panels compose children by path",
  a constraint on that half with no entry (stage 4). `pending` is withdrawn
  (D-546), so stage 2 also owes the read that tells the bridge the loop has
  taken its writes. A candidate acknowledgement is
  among stage 2's pending questions in
  `RedstoneInspector.jl/design/increments/roadmap_later_stages.md`.
- **The user guide and the API reference.** The reference is the Documenter
  build under `docs/`, deployed from master and already live over the
  current docstrings. The guide grows from the tutorial and the companions,
  and is not started. The items it must cover somewhere, whatever its
  structure, are `design/increments/roadmap_user_guide.md`, and a new one is
  added there.

## Unordered

Items with no order among them, except where a bullet says what it waits
for. Nothing else prevents any of them before the first release, but each
is low priority, additive, and lands without breaking user code, and each
may benefit from user feedback first.

- **Diagnostic records allocate** (§11.8, D-317). A report copies its
  writer's ring, so a diagnostic reported at every step allocates a record a
  step. The budgets and the floor no longer do so, since they report once per
  episode (D-583). What is left is a writer whose every batch is at fault. The log
  also keeps the records of each boundary that has any on the heap, in
  `RunLog`'s `noisy`, the pattern that lengthened the trace's pauses (D-543).
  Only a run already degraded pays it, and a cure touches §11.8's design, so
  its cost in a paced run is measured first. The finding on `StepFloor` is in
  item 3 of `design/increments/roadmap_test_suite.md`.
- **A paced loop held on its thread** (§12.2, D-592). Beside 6 busy processes a loop spawned in the
  default pool started 40% of its steps late, and one held on a thread of that pool 3.3%. `run!`
  could make its task sticky while it runs, on the thread it is on, so a call from the root task
  keeps that thread. §12.2 has the framework pin none, and a held loop waits for a busy
  device on its thread, so it needs a ruling. It gains nothing beside 3 busy processes or fewer.
  Not started. First the cause is found, and Linux is measured. The figures are in
  `design/reports/20261228_spawned_loop/report.md`.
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
- **The final release of Julia 1.14.** Until then a job under 1.14 that fails leaves CI green, and
  a failure under 1.14 blocks a push only where the cause is ours. On that release:
  - `CI.yml` drops `continue-on-error`, and its matrix takes `1.14` for `~1.14.0-0`;
  - the two passages of `design/rules/code_rules.md` on the time before the release go, under "The
    gate" and in the paragraph on CI;
  - the gate runs on the final version, and the two versions are compared again on a quiet machine
    with `JULIA_OBJCACHE=0`, since 1.14 otherwise loads native code from its cache on disk;
  - the user rules on whether 1.14 becomes the primary version, the one that the gate runs under both
    sets of flags. The minimum version, now 1.13, is settled at the first release.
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
- **A step of `Rodas5P` that leaves from near a singular slope** (§10.2, D-605). It can miss its tolerance by
  far without a sign, where a force follows the direction of a velocity and does not vanish with its size. The
  docstring names the smooth forms that cure it, and nothing in the framework guards it. The error reached
  `7e-3` at both tolerances tried, where `BS3` held. The probes are in
  `design/increments/20261228_implicit_fable/studies/singular_slopes/`.
  - The first candidate takes a step again, shorter, where the Jacobian collapses between the step's start and
    its end. A flag in vain then costs steps and no trust. It is not measured. The end's Jacobian would be
    evaluated before the step is accepted, which touches the seam (D-604).
  - Three costs are judged with it. The end's Jacobian does not serve the next substep across a tick, so a model
    with one substep a tick pays a second one. The ratio that flags also decides the error left over, and
    may have to be near 10. A stiff rate that vanishes at a true kink, as a saturation, is flagged each time.
  - It is judged on `mid.jl`, `tyre.jl` and `sign.jl`, and on a start so near that the step it asks for is
    under `h_min`.
- **A fixed-step form of `Rodas5P`** (§10.2, §10.5, D-594). `Rodas5P` is the adaptive implicit method. The
  form takes one step a tick, with no error test, so its cost is the same whatever the stiffness. Not
  started. It is a public choice, so it needs a ruling, and that ruling says whether it refuses a partial that is
  not finite.
  - With 10 ms ticks and a fast rate of 1e4 rad/s, `BS3`, the adaptive form and the fixed one cost 698,
    370 and 70 µs per simulated second at 4 states, and 2600, 8148 and 1523 at 48. The machine was
    loaded. The fixed form's end error was 5 to 6 times the adaptive one's. Nothing bounds it, and in a
    step of 10 ms the form keeps 0.75 of a mode at 350 rad/s without a sign. The figures are in section 8
    of `design/increments/20261228_implicit_fable/notes_implicit_fable.md`.
  - A partial that is not finite is read as zero, and the adaptive form pays for that in steps, by its
    error test. The fixed form has no such test, so its run can diverge. A parked body with an airspeed
    lag of 2 ms reached 1e226 in one second of 10 ms ticks without an error, and one of 1 ms threw
    `NonfiniteState`. Under a smooth `norm` both ran
    (`design/increments/20261228_implicit_fable/studies/fixed_form/singular_row.jl`), and so they did under
    ForwardDiff's `nansafe_mode` (`studies/singular_slopes/fixed_form_nansafe.txt` there).
- **`Rodas5P` at 50 states and more** (§10.2, D-594, D-596). Two steps, the second judged again after
  the first, since cheaper linear algebra moves its break-even. The figures are in
  `design/increments/20261228_implicit_fable/notes_implicit_fable.md`.
  - Sparse or block linear algebra, and a coloured seeding, from the structure the build already
    has.
  - A W-method with one Jacobian per tick, for a dear flow. `ROS34PW2` is the candidate (D-596).
- **A check for a dependence hidden from the Jacobian** (§10.2, §14.10, D-599). It compares `J·v` with one
  difference of the flow along `v`, and finds a stop-gradient that no declaration shows. How often it
  warns in vain at a kink is measured first. It must pass over a row with a partial read as zero.
- **The attempt budget at a very fast state** (§10.2, D-594). At a fast rate times tick period of 1e4 some
  steps of `Rodas5P` still spend it, under the fivefold shrink too.
- **The state that `NonfiniteState` names under `Rodas5P`** (§10.2, D-594). The solve spreads a `NaN` over
  the whole stage, so `_check_finite!` names the first state of the model, where `BS3` and `DP5` name
  the one at fault. Seen with two uncoupled states, the second of which turns `NaN` in mid-run. The cold
  review of the stepper seam's second round found it, and it is older.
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

- **A cheaper quiet publication** (§11.2, §11.8). Each writer's status holds two sets of
  counts, a counter per kind in each, and every publication copies and compares them with
  nothing to report. One more kind took about 15 ns a step of a light model. The loop
  could skip the counts where nothing was reported. Not started, and it needs its own
  design and measurement. The figures are in
  `design/increments/20261226_abandoned_device/notes_abandoned_device.md`.
- **Whether to split the `Model`** (§10.2, D-317, D-534, D-604). One part would be the system, with the
  deployment, the executor and the diagnostics. The other would be its integration, with the stepper and
  the run's position. The scratch models of `trim!` and `linearize` use the first part alone, and have
  `nothing` for a stepper today. An open question, which was never prototyped, and an increment of its own.
  It would not make the stepper seam's contract any stricter. The analysis is in
  `design/increments/20261230_stepper_seam/notes_stepper_seam.md`, under the third round.

## Deviations

What is built otherwise than a ruling says. Transactional: the commit introducing a deviation adds
its bullet, and the one retiring it deletes it. Where the code's shape is coherent and the ruling
may be what moves, the call is the user's. The ruling lands by the route its change takes
(`design/rules/increment_rules.md`), and the bullet retires with it.
