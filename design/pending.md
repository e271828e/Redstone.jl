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

- **The test suite's time and weight.** The rulings, each item's design
  and the open decisions are `design/increments/roadmap_test_suite.md`. The
  figures are the audit's, `design/reports/20261206_test_suite_audit/`.
  Stage reached: the report is committed as `77ce6e6b`. The parallel
  runner is landed as `fcc6aa37`, reviewed cold, fixed as `27d236b1`,
  verified and pushed, and CI passed on Linux and Windows. Its record is
  `design/increments/20261206_parallel_runner/notes_parallel_runner.md`.
  The library's split is landed as `e35f7fe1` and `6ddf1699`, with its
  rulings, checks and figures in the roadmap's item 2. Next is the
  allocation checks' rework, ruled as R14 to R17 of the roadmap. Its trial
  is run, with the figures in the roadmap's item 3 and the worktree and
  probes named there, and the form is ruled as R18. The library's sites
  are converted as `587981dd` and the canary is `0110e30c`, with the gate
  at 12315. The eleven files with no `setup` site are converted, from
  `1b3dbdbd` to `ca92188f`, and the six with one from `ba7a443e` to
  `30f340a9`, and the examples' four as `44fd80fa`. BenchmarkTools is
  out of both test environments, as `f526d6c2`, with the gate at 12316.
  One finding on `test_stepper.jl` is recorded in the roadmap's item 3,
  whose last list says what follows: the division of the library's nine
  testsets, then the `Dual` loop. Pruning file by file comes after.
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
  friction review first, then the exported-name audit. Until the second
  runs the module exports nothing (D-226). It decides the export list, the
  extension-only surface, the operator side's packaging and the boundary
  cases, `peek` among them (D-270). The scope and the items are
  `design/increments/roadmap_api_audit.md`.
- **The API docstrings' two later passes**, under
  `design/rules/docstring_rules.md`. Unexported names keep their docstrings
  as they are.
  - The examples pass gives each entry point that earns one a `jldoctest`
    block under rules 35 to 38. `output_passthrough` earns one, since no
    example calls it. The pilot is on `Group`'s constructor (D-473). It
    follows the tutorial and the exported-name audit, since a block written
    earlier imports every name it uses.
  - The signature-and-link pass follows the audit's renames, since a rename
    costs a signature line and the Documenter build catches a stale link.
- **The `§` references in diagnostic messages.** Every message ends by
  citing a spec section, which a user without the spec cannot follow. The
  pass drops each reference or replaces it with a pointer into the
  documentation, kind by kind. Messages are presentation (D-058), and only
  `test_diagnostics.jl`'s rendering testset pins their text. It follows the
  exported-name audit, whose renames reach the messages too.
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

## Unordered

Items with no order among them. Nothing prevents any of them before the
first release, but each is low priority, additive, and lands without
breaking user code, and each may benefit from user feedback first.

- **Publication's garbage** (§9.8, §10.7, §11.2, D-269). A paced
  hardware-in-the-loop run needs that no collection pause breaks a frame
  deadline, and publication allocates at every boundary. An analysis on a
  model of real size comes first, then a ruling beside D-269, then the
  build. What it assesses is
  `design/increments/roadmap_publication_garbage.md`.
- **The NLopt fallback** (§14.8, H 4.5): `NLoptBackend(:LN_BOBYQA)` as a
  package extension, the squared and normalized objective at `stopval = 1`,
  and the nominal-activation loop it would run on.
- **Log and trace persistence.** The in-memory artifacts are settled (§11.2,
  §11.5) and nothing on-disk is. These questions wait for real users:
  - the HDF5 export scope, the whole snapshot log or selected subtrees;
  - field-handle summarization over retained snapshots, as
    `getproperty`-style navigation of a run's history, with §11.2's
    skip-or-summarize rule for field handles, which has no entry;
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
  `_inputs_spelling` in `src/declare.jl` (§13.2).
- **`Dual` allocation coverage for the library** (§9.8, §13.7). The
  allocation testsets in `test_library.jl` measure phase bodies at `Float64`
  alone. Extend each continuous component's testset with the loop over
  `(Float64, LinearizeDual)` that `test_executor.jl` runs over
  `bare_ports_world`. A `Dual` model freezes the discrete tier and compiles
  events out, so the sweep says nothing about the discrete components. The
  standing rule for new library components is in `rules/brief_rules.md`.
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
- **The stored `saturated` code of the discrete controllers** (§5.4, D-383,
  D-500). `DiscretePID` and `DiscreteLQRTracker` write their saturation
  code in `s_update` and publish it from `y_state`. It reaches a consumer
  one tick late, so an outer hold engages one tick after the inner command
  saturates. The question is whether they publish a fresh code from
  `y_feedthrough` instead. It was set aside as R4 of
  `design/increments/roadmap_input_feedthrough.md` until the mark landed,
  which it has. Of the two reasons for the store, the mark removes one: an
  outer controller's hold marks `saturation`, so a fresh code would close
  no cycle through it. The other is a code that flips on a tick boundary
  alone, and a discrete stage-2 output gives that too. What argues for the
  store now is something else. A stored code closes no cycle through any
  consumer, where a fresh one closes a real loop through a memoryless
  consumer that feeds the inner reference. A fresh code would also move
  the hold's timing, and with it the tutorial's results and the tables of
  `design/companions/pid_anti_windup.md`, whose section 11 holds the
  reasoning. And it would drop a field from both stores. It is a ruling
  beside D-383 first, then the library, the companions and the tutorial.
- **The code map's length.** `design/code_map.md` is read whole before any
  build in `src/` or `test/`, and it has grown to about 50k tokens over
  1823 lines. That is over 12% of a coding agent's usable context under the
  limits of `rules/increment_rules.md`, a steep price to pay before the
  first edit. `AGENTS.md` still gives it as about 27k tokens. The item
  looks into what an agent needs from the map before it builds, and what
  the entries carry beyond that. It follows the named ports' increment,
  whose record holds the finding as F7:
  `design/increments/20261203_named_ports/notes_named_ports.md`.
- **A function-typed field at depth of a root input** (§4.3, D-237,
  D-507). The leaf locations' cold reviewer saw such a root input refused
  as `IllegalPortType` with a message that calls the whole type an opaque
  leaf and names no position. The coordinator has not reproduced it. A
  loose fix: probe the message, then name the position as
  `unstorable_position` does. The aside of section 22 of
  `design/increments/20261204_leaf_locations/notes_leaf_locations.md`.

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's; a ruling lands docs-commit-first, then the bullet retires or
the code conforms.
