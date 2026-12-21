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

- **Exact types at staging** (§9.5, §9.8, §11.3, §11.4, §11.7, D-053, D-104,
  D-105, D-270, D-492, D-545). Ruled on 2026-12-21, beside staging's garbage. A
  staged value is of its root input's declared type or its entry is refused,
  on both writers, so no `stage!` converts. The fifth budget of §9.8 covers
  the harness writer too, with a pin on `stage!(sim, …)`. `peek` and
  `pending` are removed before the release. Stage reached: ruled and not
  started. The spec, the log and the code are unchanged, and the spec edit
  is part of the item. It waits for staging's garbage, the sub-bullet below,
  to close. The item also rules the budget past 32 pairs a call, where §9.8
  and the docstring of `stage!` state no bound and a splatted call
  allocates. The rulings, their reasons, the alternatives rejected and what
  is open are
  `design/increments/20261221_exact_staging/notes_exact_staging.md`.
- **Publication's garbage** (§9.8, §11.4, §11.5, D-029, D-176, D-202, D-528,
  D-530, D-540). A paced hardware-in-the-loop run needs that no collection
  pause breaks a frame deadline. The plan, where each step's rulings live
  and what stays open are
  `design/increments/roadmap_publication_garbage.md`. The trace's kept
  records were cured on 2026-12-21 (D-543), and staging's garbage, the
  other source on the input path, comes next. Its figures are in
  sections 5.1 and 5.6 of `design/reports/20261219_lateness_quiet/report.md`,
  whose `harness/` holds `stage_sites.jl`, which counts each site's
  allocation, and `rt2.jl`, a paced harness with a staging device and a stamp
  on each collection. Left after it: the roadmap's "Open after both".
  - **Staging's garbage.** One `stage!` of four inputs allocates 1.5 kB and
    34 objects. `_normalize` in `src/dataplane.jl` takes 1184 B and 27
    objects of it: an `Any` vector, a mask vector, a findings vector, a
    batch built through a splat, and a dynamic `convert` per value.
    `stage_batch!` boxes the batch in a `RefValue`, the one allocation a
    stage pays by D-202's Rationale. The code that meets D-545's budget is
    committed as `e2185ca0` and not pushed.
    - Stage reached: prototyped, ruled and measured, and the design landed
      on 2026-12-21 as D-545 with its passages in §9.8, §11.1, §11.4 and
      §11.7. A clean `stage!` through a handle allocates nothing, and the
      cell holds its batch itself, under a word the loop only tries.
    - The rulings, the figures and what is open are
      `design/increments/20261221_staging_garbage/notes_staging_garbage.md`.
    - The user ruled the two points the notes held open on 2026-12-21: the
      stall beside a hot-loop stager does not hold the increment, and only
      the staging device's row gates on lateness.
    - The gate and the examples' tests passed on the patched tip. The cold
      review reported on 2026-12-21, and the user ruled on its findings and
      on its probe of the stall, which does not hold the push.
    - The review's fixes are committed as `79764489`, on a green gate, and
      the reviewer's check of the delta found nothing wrong.
    - Left: the user's diff, the push and the scratch. The notes file is
      the record.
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
  and the boundary cases, `peek` among them (D-270). The scope and the
  items are `design/increments/roadmap_api_audit.md`.
- **The API docstrings' two later passes**, under
  `design/rules/docstring_rules.md`. An unexported name's docstring follows
  the comment rules of `design/rules/code_rules.md`.
  - The examples pass gives each docstring that earns one a `jldoctest`
    block under rules 35 to 46. The rules were settled on 2026-12-15, ahead
    of the order, and the pilot of rule 48 is done. Eight blocks exist, on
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
  the cockpit, panels over the bridge. What the spec owes, each ruled when
  its stage reaches it: the handle's control verbs and the log-tail view,
  and §11.6's front-end passages checked against the bridge's ruled design,
  its binding and its exit, since a closed tab ends no bridge loop (stage
  2); and a ruling on how §11.7's client half spells a panel, as a
  description, and on §11.7's "assembly panels compose children by path",
  a constraint on that half with no entry (stage 4). `pending` goes under
  "Exact types at staging" above, so stage 2 also owes the read that tells
  the bridge the loop has taken its writes. A candidate acknowledgement is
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

## Unordered

Items with no order among them. Nothing prevents any of them before the
first release, but each is low priority, additive, and lands without
breaking user code, and each may benefit from user feedback first.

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
    times their size, and `replay!` builds a record and a closure for every
    batch (§11.5, D-543). It also builds a whole `Writer` for each recorded
    schema, in `_replay_writer` (`src/trace.jl`), whose staging cell nothing
    uses, so the question includes what a replayed writer is;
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
  `_inputs_spelling` in `src/declare.jl` (§13.2). It also covers three bare
  `catch` blocks that take an interrupt for a failed conversion or lookup, in
  `_normalize` (`src/dataplane.jl`), in the compilation of a replayed record
  (`src/trace.jl`) and in `_constant` (`src/descriptor.jl`).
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

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's; a ruling lands docs-commit-first, then the bullet retires or
the code conforms.
