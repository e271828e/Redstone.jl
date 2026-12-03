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
- **The root input's probe value: parked behind the strict chain** (§9.3,
  D-501, D-503, D-505). The increment that makes `probe_value`'s chain
  mirror the leaf walk is landed, reviewed cold, fixed and pushed, as
  `0c21ac35` and `bcc71b70`. The user ratified the coordinator's decisions
  A1 to A7 on 2026-12-03 and ruled the review's first open question as
  D-503, with D-505 after it: the chain consults the unparameterized
  name's zero-argument constructor, such as `RQuat()` for `RQuat{T}`, and
  passes over a vararg method. The docs landed with both entries, and the
  code as `8f757f2b`, with the full suite at 11602 of 11602 on the real
  tree. The same day the user ruled a strict chain in another session,
  which supersedes D-503 and D-505 and is in neither the spec nor the log
  yet. As that session reports it, a struct's owner states its probe value
  through a `probe_value` method, the `T()` arm and the fallback to the
  fields go, and the store rebuilds a struct without calling its
  constructor. The user parked this item on that ruling. `8f757f2b` stays
  on master, not reverted, until the strict chain's increment deletes its
  lines. Stage reached: the delta check of `8f757f2b` found no defect
  against D-503 and D-505, and left two judgment calls, two missing tests
  and two nits, recorded with no fixer. One of them makes master worse
  than it was: a keyword splat on the unparameterized name now recurses,
  and the build stops with a frame that names a method the author never
  wrote. Their fixes and the user's diff-verification are deferred until
  the strict chain's prototype passes the gate. If that prototype meets a
  blocker, D-503 stays the standing design and both come due. The scratch
  is cleared. The record, with the rulings in sections 12 and 13, the
  parking in section 14 and the delta check in section 15, is
  `design/increments/20261202_probe_value/notes_probe_value.md`, and the
  strict chain's is
  `design/increments/20261203_no_constructors/notes_no_constructors.md`.
- **Placement refuses what the leaf walk cannot rebuild** (§7.1, §8.2,
  §9.3, D-237, D-263). The probe value review's other two open questions
  are one gap. A struct with no positional constructor on its concrete
  type builds and fails at `init!`, or throws a raw `MethodError` at
  build, or takes a `MissingProbeValue` whose remedies cannot work. A
  struct with a `Char` field takes one that asks for type piracy. A
  `SizedVector`, and a field handle whose parameters a bound couples,
  throw a raw `TypeError` from `retype`. The user settled three changes
  and withdrew the first the same day. The store is to rebuild a struct
  without calling its constructor, in an increment of its own that
  follows this one and also carries the `Char` field's refusal, so the
  constructor check in `place!` is not built. This increment keeps two
  changes: a storage check in the mutability test's static-array arm, and
  a refusal in place of `retype`'s raw throw that names `Pinned`, with one
  new reason of `IllegalPortType`. Stage reached: the analysis is recorded
  with its probes, the rulings S1 to S4 and the checks' measured cost. The
  prototype is in flight in `../Redstone.jl-worktrees/walk_refusals`, cut
  at `8f757f2b` and reduced to the two changes, and the readings round
  with the user comes next. The record is
  `design/increments/20261203_walk_refusals/notes_walk_refusals.md`, whose
  section 7 has the launch and section 8 the rescope. It precedes the API
  audit, whose friction review would meet these types.
- **The framework calls no constructor of a type it does not own** (§4.3,
  §7.1, §9.3, D-501, D-503, D-505). The store is to rebuild a struct from
  its leaves without its constructor, and `probe_value`'s chain is to
  value a struct through its owner's method alone, with no `P()` arm and
  no fallback to the fields' probe values. The user ruled the strict chain
  on 2026-12-03 and ratified the rulings N1 to N7. The increment
  supersedes D-503 and D-505, amends D-501, carries the `Char` field's
  refusal and stands in for the constructor check of the bullet above.
  Stage reached: the analysis is recorded with its probes, the rulings and
  the seams left for the readings round, and neither the docs amendment
  nor a prototype exists. The amendment lands first, and the prototype is
  cut at the walk refusals' code commit. The record is
  `design/increments/20261203_no_constructors/notes_no_constructors.md`.
  It precedes the API audit for the reason the bullet above gives.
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
- **The build's time on a large model** (§9.1, D-315). A warm build of the
  examples' aircraft under `flight_modes`, 33 components, takes 9 ms at the
  activations `(Float64, ProbeDual)`. A fleet of ten under one root takes
  614 ms and a fleet of forty 32 s, with the cube of the count. The cause
  is found. `terminal_producer` finds a level and a parent by linear
  search, so one call costs time in proportion to the count, and
  `cell_layout` resolves every input face of the model once per root
  input. A level's width does not matter. The scans are fixed:
  `cell_layout` and `_check_wires` now group each root input's consumers in
  one pass, and the fleet of ten builds in about 120 ms. That leaves the
  build at the square of the count, and two changes, each measured on a
  prototype. The first gives `Structure` index tables for the lookups, and
  brings the build to 104 ms at ten aircraft and 0.44 s at forty. It is a
  ruling beside D-315 first, which says that `Structure` holds no resolved
  table. The second is the Kahn loop of `_outputs`, a square with a small
  constant. The figures, the four shapes measured, the
  prototypes' patches and what was not measured are
  `design/reports/20261203_build_time_large_model/report.md`.
- **The first build's compile on a heavy root** (§9.7, D-289). The first
  build of a session takes about 3.5 s for the examples' aircraft and 14 to
  15 s for a fleet of ten, against 0.6 s warm. The growth is LLVM's time on
  methods that move the root by value, about 0.1 s per aircraft and per
  method. It ends at eleven aircraft, where the root passes 32 kB and Julia
  stops storing it inline. Two sites of the framework compile for the
  root's type: the table of instances in `Structure`'s constructor, through
  `Base` methods, and a `Group`'s three wire declarations. A prototype of
  both, thirteen lines, leaves no method of the framework typed by the
  root, and the fleet with plain wires then builds first in 3.8 s. The user
  took the first site as a loose fix on 2026-12-03, and the second is
  proposed. Two questions follow them: whether D-289's specialization test
  should count such methods, and what the documentation says of a wire
  function on a large root, where a closure over a generator still costs
  7 s. Section 6 of
  `design/reports/20261203_build_time_large_model/report.md` holds the
  figures and the patches.

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's; a ruling lands docs-commit-first, then the bullet retires or
the code conforms.
