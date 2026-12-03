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

- **The inspector takes the descriptor's format 3.0** (§13.9, D-483,
  D-500). The descriptor now carries `no_feedthrough` on each input face
  of a primitive, and the schema names that face `PrimitiveInputFace`,
  with `PrimitiveFace` left as the output face. The released page derives
  the feedthrough edges from the stage lists, so it must skip a marked
  face, or it draws a loop in a model that builds. The work is the
  inspector repo's: the schema's copy with the generated types, the edge
  derivation, the fixtures rebuilt at a core pin that holds `7d3dbbf0`,
  and `RedstoneInspector.jl/design/descriptor_design.md`, which names
  `PrimitiveFace`. It follows the core's push of 2026-12-03, which carried
  the mark. The mark's record is
  `design/increments/20261202_input_mark/notes_input_mark.md`, and its
  analysis `design/increments/roadmap_input_feedthrough.md`.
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
- **The root input's probe value: the unparameterized name's default**
  (§9.3, D-501, D-503). The increment that makes `probe_value`'s chain
  mirror the leaf walk is landed, reviewed cold, fixed and pushed, as
  `0c21ac35` and `bcc71b70`. The user ratified the coordinator's decisions
  A1 to A7 on 2026-12-03, with two wordings for the lift's frame, and
  ruled the review's first open question as D-503. A zero-argument
  constructor on the unparameterized type, such as `RQuat()` for
  `RQuat{T}`, was not consulted, and a normalizing constructor then
  yielded a NaN probe value in silence. The chain now consults it where
  the declared type has none, and keeps its value where it is of the
  declared type. Stage reached: the docs have landed, with D-503. D-503's
  code with the two wordings, its delta check, the user's
  diff-verification, the push and the clearing of the scratch are left.
  The record, with the rulings in section 12 and the scratch's paths, is
  `design/increments/20261202_probe_value/notes_probe_value.md`. It
  precedes the next bullet, whose prototype is cut after this code lands.
- **Placement refuses what the leaf walk cannot rebuild** (§7.1, §8.2,
  §9.3, D-237, D-263). The probe value review's other two open questions
  are one gap. A struct with no positional constructor on its concrete
  type builds and fails at `init!`, or throws a raw `MethodError` at
  build, or takes a `MissingProbeValue` whose remedies cannot work. A
  struct with a `Char` field takes one that asks for type piracy. A
  `SizedVector`, and a field handle whose parameters a bound couples,
  throw a raw `TypeError` from `retype`. The user settled three changes:
  a constructor check in `place!`, a storage check in the mutability
  test's static-array arm, and a refusal in place of `retype`'s raw
  throw that names `Pinned`. Each of the first and the third adds a
  reason to `IllegalPortType`. Stage reached: the analysis is recorded
  with its probes, the rulings S1 to S4, the seams left for the readings
  round and the checks' measured cost, and no prototype exists. A fresh
  session launches it once the bullet above closes. The record is
  `design/increments/20261203_walk_refusals/notes_walk_refusals.md`. It
  precedes the API audit, whose friction review would meet these types.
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
- **The cursor under a forced interrupt, and the walk's loss on a chain of
  trivial stages** (§12.4, §13.4, D-502). Two findings of 2026-12-03 wait
  for a ruling. The first is that the walk D-502 compiles can name a stage
  that has returned. Where a stage with no call in it follows one behind a
  call in a chunk, the compiler drops the clear between them, and a forced
  interrupt landing in the second is framed as the first's. §13.4 says it
  finds no component. The examples' aircraft has the window, at the
  elevator lag's `x_deriv`. Two variants do not have it: the one that keeps
  the cursor on each entry, and a candidate that keeps the landed walk and
  writes the cursor with stores the compiler keeps. On a fleet of ten
  aircraft, 330 components, those two and the landed code run at 0.93, 0.86
  and 0.78 of the code before D-499. The second finding is that the loss on
  the chain of 64 one-multiply components, 3 to 12% on an Apple M4, is the
  processor's. The time a value takes through a cell depends on how many
  instructions separate the cell's store from the load that reads it, and
  the landed walk leaves none. The same chain on x86 is unmeasured. The
  figures, the candidates and the candidate's patch are
  `design/reports/20261203_cursor_forced_interrupt_and_chain/report.md`.
  The first investigation's are
  `design/reports/20261202_cursor_dispatch_clear/report.md`.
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
- **The build's time on a large model.** A warm build of the examples'
  aircraft under `flight_modes`, 33 components, takes 9.1 ms at the
  activations `(Float64, ProbeDual)`. A fleet of ten of them under one
  root, 330 components, takes 626 ms. That is 69 times as long for 10 times
  the components, near the square of the count. Both figures are the best
  of five on Julia 1.13.3, taken on 2026-12-03 at `e54cb23e`, and they are
  the only two points. The cause is unknown. The fleet's root passes every
  aircraft's inputs through with `input_passthrough`, so one wide level's
  wiring is a candidate beside the build's own passes, and neither was
  examined. The item times each step of the build on fleets of several
  sizes, and on a deep model of the same count, to find which step grows
  and whether a level's width or the count of components drives it. The
  first build of a session, which compiles, is unmeasured. The fleet is
  built as in
  `design/reports/20261203_cursor_forced_interrupt_and_chain/probes/ab_aircraft.jl`.

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's; a ruling lands docs-commit-first, then the bullet retires or
the code conforms.

- **Named ports on the junction and the unpack** (§6.2, §13.7, D-311). A
  junction's inputs and an unpack's outputs take names in place of a count,
  as in `Pack{Float64, (:h, :V)}()` and `Unpack{Float64, (:δe, :δt)}()`, and
  the constructors refuse a count below one, no name and a repeated name. The
  spec and D-311 name the inputs `in1` to `inN` alone, and the docstrings
  say nothing of the names. The user settled the shape and ordered the code
  first. The docstrings, then the spec, a log entry and the inventory's row
  are left, each for the user's approval. The record, with the rulings and
  the findings, is
  `design/increments/20261203_named_ports/notes_named_ports.md`.
