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

- **Staging's garbage** (§9.8, §11.4, D-202). A device that stages at every
  frame makes the framework allocate on the loop's input path. One `stage!`
  of four inputs costs 1.5 kB and 34 objects, all dead by the next drain.
  `_normalize` in `src/dataplane.jl` takes 1184 B and 27 objects of it: an
  `Any` vector, a mask vector, a findings vector, a batch built through a
  splat, and a dynamic `convert` per value. `stage_batch!` boxes the batch in
  a `RefValue`, the one allocation a stage pays by D-202's Rationale. With
  the trace off, a run that stages at every frame at 1 kHz collected about
  every 20 s, with pauses of 0.23 to 0.26 ms at the median and 1.2 ms at the
  longest. The spec sets staging no allocation budget, and the item rules
  one. The figures are in sections 5.1 and 5.6 of
  `design/reports/20261219_lateness_quiet/report.md`. Its `harness/` holds the
  probe `stage_sites.jl`, which counts each site, and `rt2.jl`, the paced
  harness with a staging device and a stamp on each collection.
- **The trace's kept records** (§9.8, §11.5, D-029, D-176, D-528, D-530). The
  trace keeps every drained batch on the heap for the life of the run.
  `_record!` in `src/trace.jl` allocates a `Vector{Pair{Int,Any}}`, boxes each
  value into it and pushes a `TraceBatch`, 611 B and 14 objects for four
  inputs. Each collection pays for the records kept since the last, the
  fault step 1 of publication's garbage cured in the log by mapping it outside
  the collector's count (D-528, D-530). The trace is on by default (D-029), so
  every run with a staging device pays it. At 80% load a collection then took
  3.8 to 6.8 ms, and 41 to 115 frames in 60 s started more than 200 µs late.
  With the trace off the median pause was 0.23 to 0.26 ms. No run longer than
  60 s was measured, and no full collection ran. Two passages of §11.5 change
  with it. It calls the recording "one small allocation per drained batch",
  and it argues that cost as smaller than the snapshot publication
  allocates, which D-540 removed. It also calls the storage reversible as pure
  implementation, so the record format of D-176 may stay. The figures are in
  the same report as the staging item's.
- **Publication's garbage** (§9.8, §10.7, §11.2, D-023, D-137, D-269, D-537,
  D-539, D-540, D-541, D-542). A paced hardware-in-the-loop run needs that no
  collection pause breaks a frame deadline. The analysis is
  `design/reports/20261211_publication_garbage/report.md`, and the plan and
  its rulings are `design/increments/roadmap_publication_garbage.md`. Stage
  reached: step 1, the log in mapped storage, landed on 2026-12-16, and its
  record is `design/increments/20261214_run_log/notes_run_log.md`. No full
  collection ran in its measured paced runs. Step 2, publication into pooled
  snapshots, was pushed on 2026-12-19 after its cold review, and its record
  is `design/increments/20261217_pooled_snapshots/notes_pooled_snapshots.md`.
  Ahead of it landed the table's type as a parameter (D-537) and a safepoint
  at every call on a device handle and at the simulation's two polled reads
  (D-539, D-541). A quiet publication allocates nothing, and no collection
  ran in the paced runs whose devices are quiet. The roadmap's third item, the
  two spec corrections in §9.8 and §12.2, landed on 2026-12-19 as D-542.
  Lateness was read on a quiet machine the same day, in
  `design/reports/20261219_lateness_quiet/report.md`. With quiet devices no
  frame started more than 63 µs late. With an allocating device the worst
  frame is 300 to 405 µs late, later than before step 2. Staging's garbage
  and the trace's kept records, found in the same report, are the two
  bullets above. Left: the rest of the roadmap's "Open after both".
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
  a constraint on that half with no entry (stage 4).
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
