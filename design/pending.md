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

- **A writer's drain compiles inside the loop** (§9.7, §11.4, §12.7, D-260,
  D-289, D-544). A door builds each writer's drain thunk in `_compile_drains!`
  (`src/roster.jl`), but nothing compiles it there. The loop calls every
  thunk at every frame top, staged or not, through an untyped field. So the
  thunk's body, the scatter `_apply!` and the trace's write, compiles in the
  first frame of the first run that holds a writer of that type, after the
  pacer's anchor. A paced run starts with that debt. It is 25 ms for a writer
  of 4 faces with the trace on, and for one of 300 it is 480 ms with the
  trace off and 760 ms with it on. A replay's thunk runs only
  when a record is due, so it compiles mid-run, in the first frame that
  applies a record of its writer: 33 ms for 4 faces and 775 ms for 300. A
  process that has drained that writer type live under the same trace switch
  pays only the thunk's shell there. A process pays once per writer type and
  per trace switch, since the trace's type is part of the thunk's. The loop's
  own compile, about 215 ms in the first frame's call, precedes the anchor
  and costs a paced run nothing.
  - Stage reached: probed, prototyped and ruled. The prototype compiles each thunk at the door with `precompile`,
    and one replay thunk per recorded writer once the run's trace exists.
    A paced first run then carries no debt, with devices rostered or
    without, and `precompile` reaches the whole call graph. A later door's
    call on a compiled thunk type costs 0.005 to 0.02 ms. The gate passes on
    the prototype, its summed file times 1.2 % over the baseline's, within
    the noise. Two pins read `test_build.jl`'s `specialization_counts`
    across the door and across the frames after it, on writer widths no
    other test drains, and three mutants turn them red.
  - The probes, their outputs and the prototype's patch are
    `design/increments/20261221_drain_compile/`. The earlier figure of
    733 ms, from
    `design/increments/20261220_trace_storage/probes/compile300.out`, timed
    a first `step!` that staged first, so it could not tell the first frame
    from the first drain, and it held the loop's own compile.
  - The six readings were ruled on 2026-12-21, and they are in the notes,
    `design/increments/20261221_drain_compile/notes_drain_compile.md`, with
    what was found beside the item: how the compile grows with a writer's
    width, and a floor of 20 ms per writer type in the trace's write.
  - D-544 and its passages in §9.7, §11.4 and §12.7 landed as `88fd25c3`,
    without their figures. The prototype's patch stands on that commit, and
    its pins, mutants and gate passed there.
  - The figures are in §11.4 and D-544's Rationale as `8663dbd1`, the
    record is the notes file, and the code is committed as `b177a09a`, the
    gate passing on it with 13 764 assertions.
  - Left: the cold review, its fixes, the user's read of the diff and the
    push.
- **Two helpers of the generated functions compile again per type** (§9.7,
  D-289). `_bundle_expr` (`src/executor.jl`) builds a bundle's arguments in
  a `map` whose closure captures the state type, so the `collect` over it
  compiles again for every continuous state type, at about 6 ms each. The
  four expression builders of `src/leaves.jl`, and `_atom` with them, take
  the type they walk as `::Type{P}`, so each compiles again for every type.
  Both rewrites emit the same code. From `build` through the first `step!`
  they save 2 to 5 % on models of 10 to 128 components, and 9 to 11 % on two
  models of 64 distinct state types written to stress the cost. A first
  `linearize` pays again, since the state type at `Dual` is new. The audit,
  the rewrites' text and the figures are
  `design/reports/20261221_generator_compile/report.md`.
  - A loose fix in two commits, with no ruling. `_bundle_expr` takes a loop,
    as `_record_size` did, and has no pin. The builders take the type with
    `@nospecialize`, with a pin through `test_build.jl`'s
    `specialization_counts` across a build of a new type and a second
    sentence on the caveat in `design/rules/code_rules.md`. A change to
    `leaves.jl` runs the gate.
  - Not part of the item: the report's third rewrite, and the four
    generators that compile again per tuple width.
  - Not looked into: the per-type compile costs outside the generators that
    the report's section 5 reads off one trace.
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
    stage pays by D-202's Rationale. The spec sets staging no allocation
    budget yet.
    - Stage reached: ruled in part on 2026-12-21, and the prototype
      launched. A clean `stage!` through a handle is to allocate nothing,
      and the cell is to hold its batch itself, under a word the loop only
      tries.
    - The rulings, what waits for the prototype's readings and the accepting
      figures are
      `design/increments/20261221_staging_garbage/notes_staging_garbage.md`.
    - Left: the readings round, the docs commit, the record, the patch and
      the cold review. The code lands after the drain's compile, the first
      bullet, whose patch the prototype's worktree carries.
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
  - what a loaded trace is in memory, and whether replay reads it packed.
    `trace(sim)` decodes the run's bytes into heap records of about six
    times their size, and `replay!` builds a record and a closure for every
    batch (§11.5, D-543);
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
