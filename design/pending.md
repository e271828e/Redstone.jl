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
- **`probe_value`'s chain misses types with no invariant of their own**
  (§9.3, D-051). The build refuses a root input of three kinds as
  `MissingProbeValue`, each measured on 2026-12-01:
  - a `Tuple` or a `NamedTuple`, since the chain ends at the
    zero-argument constructor and neither type has one;
  - a `Number` that is not a `Real`, such as `ComplexF64`, since the first
    arm covers `Real` alone and `Complex` has no zero-argument constructor;
  - a static array whose element type has no `zero`, such as an `SVector`
    of enums, of `NamedTuple`s or of structs with a default, since that
    arm calls `zero(P)`.

  None of these types has a constructor that could hold an invariant. The
  remedy the diagnostic names is a `probe_value` method on the container,
  which is type piracy where every type in it is Base's, as for
  `ComplexF64`. The cure gives each kind an arm that builds the value from
  its parts': `zero` for a `Number`, the element type's `probe_value` for a
  static array, and each field's for a tuple. A user's struct stays the one
  type whose author states a default. The change amends §9.3 and D-051,
  and tests each path that reads or writes a root input on such a face:
  `stage!`, `get_input_face`, a condition and trim. A container holding a
  struct with no value then fails inside its arm, and the diagnostic must
  name the inner type, not the container. A Unitful quantity is a `Number`
  with one field, so the `Number` arm would cover it too, untested. It
  precedes the API audit, whose friction review would otherwise meet
  these refusals.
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
- **The cycle diagnosis's open questions** (§5.4, §13.8, D-493). The
  increment that dropped the classification closed with the user's
  questions open: the message's last clause, the tutorial's paragraph on
  it, folding `_probe_direct!` into `probe_stage2`'s loop, and whether
  §5.4's fallback archetype fits its own hop test. Each, with the
  coordinator's reading, is section 17 of
  `design/increments/20261202_drop_cycle_classification/notes_drop_cycle_classification.md`.
- **A tracking controller in its own standby loop** (§5.3, §5.4, §8.3,
  D-493). `DiscretePID`'s `y_direct` does not read `v`, which enters
  `s_update` alone, but stage-2 conservatism presumes that `u` depends on
  it. The standby pattern wires `v` from a switch that selects the
  controller's own `u`, so the build refuses an `AlgebraicCycle` that is
  artificial by §5.4's test. The tutorial's engage chapter breaks it with
  a `UnitDelay` on each selected command, at one base tick of lag.
  `PID`, `LQRTracker` and `DiscreteLQRTracker` have the same shape. The
  refusal is recorded in `design/companions/pid_anti_windup.md`. Two
  cures, discussed with the user on 2026-12-02 and not probed:
  - Split the controller into an assembly. An assembly is a plain struct
    with component fields (§8.4, D-039), so the type, its constructor and
    the dispatch on `AbstractPID` stay. An integral child holds `q`,
    publishes it from `y_state`, and updates from `r`, `y`, `v` and the
    law's fresh `u`. A law child computes `u` from `q` as it stands. The
    loop then ends at an input of a child with no stage-2 output, and the
    order is the textbook's. The boundary is today's, and `q` travels on
    an inner wire. Its costs: `q` becomes a declared port of the child,
    so it is public under §8.3, listed, logged, addressable and part of
    what a substitute must publish. A `state` read of the integral term
    moves to the child's path, as in the tutorial's loop and engage
    chapters. A parameter port read by both halves fans in through
    `input_wires`. Whether a read of the boundary port by path still
    resolves is unchecked. The engage chapter would drop its delays.
  - Declare which inputs a stage-2 port reads, and schedule on it. This
    is D-493's third rejected alternative. It dissolves the loop without
    splitting any component. D-493 rejected it partly because no
    component tree had shown a loop the ladder handles badly, and the
    library's own standby pattern, whose only answers are a delay or a
    split of every controller, is evidence toward it.

  To rule: either cure, or neither, keeping the delay.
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
  `_inputs_spelling` in `src/declare.jl` (§13.2).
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
- **The status on the simulation's display** (§12.6, §11.8, D-476). The
  display prints `warnings: none` above a status that holds occurrences,
  since `warnings(sim)` is the artifacts' lists and runtime warnings live
  in the status. One line of the latest status's counts under the devices
  would show them. Raised on 2026-12-01 by
  `design/reports/20261201_staged_write_dropped/report.md`, option B, and
  not prototyped. To rule: whether the display takes the line.
- **A staged call reads the claim index while a roster change rewrites
  it** (§11.3, §11.4, §11.8, Appendix C). `reclaim!` empties and refills
  the claim index in place, and a `stage!` on another task reads it
  unsynchronized, so the read throws `UndefRefError` a few times in
  200,000 calls. Both calls are stopped-simulation calls, since the roster
  is frozen per run (D-106), so the window is a roster change on one task
  beside a `stage!` on another while the simulation is stopped. It
  predates D-492. Found on 2026-12-01 by the probe
  `p07_concurrent_attach.jl` that the staged write's record keeps. To do:
  the roster change swaps a fresh index in, or the read takes the roster's
  lock. The same read leaves `_normalize` its race arm. A harness face off
  both the surface the call read and the index is recorded as
  `OutOfClaimEntry` with no incumbent, where §11.8 and Appendix C give
  that kind to a device alone. This bullet is the arm's record. The fix
  decides its fate. Under the lock the arm is unreachable and goes, with
  its test in `test_roster.jl`. Under a swapped index it stays reachable
  unless the writer and the index are swapped as one. Read off the code
  and not yet probed: a `stage!` that read the old harness writer merges
  its batch into a cell `reclaim!` has already taken, and the write is
  lost in silence. A swap does not cure that, and the lock does.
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
