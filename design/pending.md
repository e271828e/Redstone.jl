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
- **The cycle classifier under a selector** (§13.8, D-491). The
  classifier traced each member of a refused cycle once, at the probe
  point, so a loop through `Select`, through a `Switch` over a vector or
  through a user's own branch on a `Bool` or an enum was classed
  `:artificial`, with a remedy that cannot work on such a stage. D-491
  rules the cure: a member is traced once per combination of the values
  of its `Bool` and enum leaves, modes included, and the maps are united.
  Stage reached: the spec's amendment and the entry are landed, and the
  code is prototyped and not landed. The user's rulings and the state are
  `design/increments/20261201_classifier_selector/notes_classifier_selector.md`.
  The finding is
  `design/reports/20261201_limit_cycle_and_select_verdict/report.md`,
  finding 2. The sentence of `design/rules/code_rules.md` on a discrete
  member's cycle overstates and is corrected with the code. The pin on
  chapter 9's bypassed cycle, `probes/g04_red_test_examples.diff` in the
  report's folder, lands with whichever of this item and the tutorial's
  increment 4 comes second.
- **A staged write that cannot apply** (§11.4, §11.8, D-200, D-105).
  `stage!` on a simulation discards a write to a face that names no root
  input, or of a value that does not convert, and records it in the
  harness writer's diagnostic cell, where the author of a script does not
  look and the simulation's display shows nothing. The user accepted on
  2026-12-01 that the harness writer refuses such a write at its caller,
  which amends D-200 and D-105. A device's findings and a write to a
  claimed face stay recorded warnings. It is a small increment of its own
  and follows the classifier's, since both add a log entry and edit the
  spec, `design/code_map.md` and `design/rules/code_rules.md`. The
  finding, the reach and the prototype are
  `design/reports/20261201_staged_write_dropped/report.md`, with
  `probes/cure_harness_refusal.patch` and `probes/tests_red_today.patch`
  beside it. Unruled, both the prototype's choices: one bad entry refuses
  the whole call, and the refusal is an `ArgumentInvalid`. The report's
  status line on the simulation's display is a later question.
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
  exported-name audit, whose renames reach the messages too. The pass also
  rewords `AlgebraicCycle`'s verdict: a real verdict that rests on a member
  traced structurally reads "presumed real", since the tracer assumes every
  hop through such a member (§13.8). The classification stays `:real`.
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

## Unordered

Items with no order among them. Nothing prevents any of them before the
first release, but each is low priority, additive, and lands without
breaking user code, and each may benefit from user feedback first.

- **A framework throw inside a step is framed as a component's** (§13.4).
  A `StepError`'s message names the cursor as the catch found it, so a
  throw from the framework's own step code reads as the last stage entered;
  the `cause` and its stack trace are right. D-470 closed the one path that
  reached it. Whether the message tells a throw inside a stage body from
  one outside it is open. Evidence:
  `design/increments/20261120_descriptor_content/probe_localization_inf.jl`.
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
  which predates master's severities and its shielded `disable_sigint`. It
  is taken up when 1.15 branches or its cancellation names become public
  (JuliaLang/julia#64025), whichever comes first. The build tests for an
  `InterruptException` too, outside §12.4 and outside both reports, and
  the item covers those sites: `_passes_frame` and the guard of
  `_inputs_spelling` in `src/declare.jl` (§13.2), and the two catches of
  `_classify` in `src/tracer.jl` (§13.8, D-491).
  - **The pause wait's hang at one thread.** A real SIGINT into the pause
    wait at `-t 1` with a device rostered hangs the run: 1.13 throws the
    interrupt into whichever task is current on thread 1, which is not the
    parked loop (§12.4, D-268). Under 1.15 the pause wait is a cancellation
    point, so the case does not exist there; whether it is fixed on 1.13 is
    settled with the floor when this item lands. Evidence:
    `design/increments/20261105_interrupt_status/probe_pause_wait_t1.jl`.
  - **A forced throw inside the tail's bookkeeping.** A forced throw that
    lands in the few writes between the bookkeeping's mask and the store
    that clears the running flag leaves the lifecycle `running`, possibly
    with no record, every service refusing (§12.4, D-268). The presentation
    of the residue, the one step there that prints, now follows those
    writes. No test can place a throw in what is left. Whether a retrying
    `try` around the bookkeeping closes it is settled when this item lands.
    Evidence:
    `design/reports/20261124_doc_conformance/probes/user_rows/s12b236_masked_bookkeeping.jl`.
- **Julia 1.14 readiness.** On 1.14.0-beta2 Julia types a field read of a
  partially known `NamedTuple` as `Union{}` when inference does not know the
  names, and the process dies with an illegal instruction. The inference is
  wrong on Julia's master too. The reduction is section 3 of
  `design/reports/20261201_ctrlc_julia_114_beta2/report.md`. One testset of
  `test_trim` met it, "the seeded decisions are free past 32 of them". It
  now takes its names from a constant, which avoids the case, and the gate
  passes on the beta as on 1.13, 11297 of 11297. Stage reached: reported
  upstream as JuliaLang/julia#65408 on 2026-12-01. The item closes when the
  gate is green on 1.14.0; whether CI gains a 1.14 row is settled then.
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
- **A structured face on a cycle leaves it unclassified** (§13.8, §9.3).
  A face inside a refused cycle whose type is a `NamedTuple`, or a struct
  with no zero-argument constructor, has no probe value the classifier can
  make: `probe_value`'s default calls the type's zero-argument constructor,
  which throws. Found on 2026-12-01 while the classifier's cure was
  prototyped, by the probe `b6_tuple_on_loop.jl` the increment's record
  keeps. Under D-491 that member traces structurally, where the whole
  cluster shipped unclassified before. To do: the classifier builds such a
  face's value leaf by leaf, as it does a face's of one leaf.
- **`show(::Deployment)`'s schedule block where nothing ticks** (§9.2,
  D-484). With no schedule row the block still prints the anchors and the
  rate scopes, and with no base tick it prints `Δt_base` symbolic on the
  `A₀` row and a dash under a scope's `Δt` and `τ`. None of it bears on
  the run: the loop reads no base tick without a row, and a rate scope
  frames only the discrete components beneath it. `show(::Structure)`
  prints the anchors and the scopes as declared. To rule: whether the
  block prints its heading alone where the schedule has no rows, which
  retires D-484's last bullet. The inspector ruled so for its timing tab
  on 2026-11-29 (`RedstoneInspector.jl/design/deployment_overlay.md`
  answer 9) and does not wait on this.

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's; a ruling lands docs-commit-first, then the bullet retires or
the code conforms.
