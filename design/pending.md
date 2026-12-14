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

- **Signals are bits types** (§4.1, §4.3, §4.4, §7.3, §8.2, §13.9, D-518,
  D-519, D-520, D-521). The user ruled on 2026-12-14 that every leaf of a port
  value and every field of an `s` or `m` store value is isbits. D-518
  carries the ruling and the nine points ruled with it, and supersedes
  D-237, D-243, D-264, D-344, D-364, D-513 and D-514. D-519 and D-520 amend
  it with the rulings on the prototype's readings. Stage reached: the
  patch has landed and the cold review is done. Its findings are in the
  notes file, and D-521 rules its F1. The fixes are next. The record and the patch
  are in `design/increments/20261214_bits_only_signals/`, whose notes file
  holds the handover. The comment sweep starts from the tip that holds the
  review's fixes.
  The code owes the refusal by seven reasons of `IllegalPortType` with its
  remedies, tested at every `u_types` entry and every store field too
  (D-519), each reported once by its cause (D-520), the removal of the opaque leaf and of
  `Symbol` from the stores, an enum block that starts at its first instance,
  and the descriptor's `abstract` and `refused` kinds at format 5.0, which
  oblige a pin bump and a release of the inspector. The companions and
  the inspector's design records follow D-518 already, and the inspector's
  `pending.md` carries the pin bump. The fixtures follow with the code.
  The report's section 4 and its list of amended entries predate D-518,
  which settles the nine points and supersedes D-264 and D-344 as well, so
  D-518 and the spec win wherever they differ. The port-type refusal must
  stay in placement, after the structure step, or a failure descriptor
  carries no faces and the `refused` kind of §13.9 can never appear.
  The inventory at `dae56a98`, the machinery that gets simpler and the
  probes are `design/reports/20261214_bits_only_signals/report.md`, and the
  patterns that replace a reference signal are
  `design/companions/bits_only_signals.md`. It comes first because the log
  of "Publication's garbage" below is built on the table it leaves.
- **The comment sweep.** `src/` is cut to the comment rules of
  `design/rules/code_rules.md`: comments and the docstrings of unexported
  names, and no code. The rules, the check tool, the brief and the pilot on
  `assembly.jl` have landed. The fan-out over the other 35 files waits for
  the item above to land, and starts from the tip that holds it. The plan,
  the staffing and the rulings are
  `design/reports/20261214_comment_cleanup/README.md`.
- **A run fixes its roster** (§11.3, §12.1, §12.6, D-106, D-389, D-398).
  The user ruled two things on 2026-12-14. The roster is fixed from the
  door that opens a run to the next door: `attach!` and `detach!` are legal
  in `built` and `stopped`, and refused as `ServiceLifecycle` in
  `initialized`, as they are while `running`. And `stop!(sim)` closes an
  open run: with no loop running it ends the run before it returns, as
  `stop!(sim)` followed by a `step!` of no frame does today. A running loop
  still ends at its next frame top, and `stop!(handle)` still sets the stop
  word alone. Stage reached: ruled. The spec edit and the log entry come
  first, then a small increment whose prototype is the implementation.
  The reasons: a run is then one build, one roster and one recording
  configuration, and the trace's schema list, the log's writers and the
  status reader lose their paths for a second roster. A stepping session is
  deviceless, so a roster change inside a run changes one thing, what the
  harness may stage before the single `run!`, and a door serves that. D-106
  froze the roster against a running loop for want of a customer, and
  never weighed `initialized`. A session in progress changes its roster by
  `checkpoint`, `stop!(sim)`, `attach!` and `restore!`, which the refusal's
  message names. Rejected, until the log entry carries them: a roster
  change in `initialized` that takes effect at the next door, under which
  `init!`, `attach!`, `run!` runs without the device and says nothing; a
  `close!` verb, an exported name for what a user calls stopping; and
  `overlay!` as the remedy, which settles the state and raises the
  stepper's notice. What the build settles: `run!` and `step!` set the
  running flag with a plain store, so `stop!(sim)` needs a claim on it that
  a starting loop cannot overlap, and the termination record of a run
  closed this way takes the default stop policy. `stop!`'s docstring says
  a stop before `run!` is dropped, and `test_lifecycle.jl` pins a stop
  before `step!`, both of which change. By a rough count about 24
  `attach!` and `detach!` calls of the suite follow a door with no step
  between, and about 10 follow a step. Read from the code and not run: a
  checkpoint holds no roster and every door installs the writers afresh,
  so `restore!` crosses a roster change. D-106's addition on record,
  attach for pure readers, stays open, and it would bring a second roster
  back to the status log. The inspector's `inspect(sim)` attaches, so its
  design records take one sentence. The item lands before the log's
  prototype of "Publication's garbage" starts. Whether it goes ahead of the
  comment sweep is not ruled.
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
  - The examples pass gives each entry point that earns one a `jldoctest`
    block under rules 35 to 38. `output_passthrough` earns one, since no
    example calls it. The pilot is on `Group`'s constructor (D-473). It
    follows the tutorial and the exported-name audit, since a block written
    earlier imports every name it uses.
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

## Unordered

Items with no order among them. Nothing prevents any of them before the
first release, but each is low priority, additive, and lands without
breaking user code, and each may benefit from user feedback first.

- **Publication's garbage** (§9.8, §10.7, §11.2, D-023, D-137, D-269). A
  paced hardware-in-the-loop run needs that no collection pause breaks a
  frame deadline. Stage reached: the analysis is done, in
  `design/reports/20261211_publication_garbage/report.md`. The log's
  retained snapshots cause the long pauses, and two prototypes together
  remove every collection from a quiet paced run: a log in rows of bits
  types, and publication into pooled snapshots. The log's nine decisions
  are ruled, the last on 2026-12-14. Its build starts from a fresh
  prototype once "Signals are bits types", "A run fixes its roster" and
  the comment sweep have landed. The first removes the log's storage for
  reference cells, and the second gives a log one roster. The plan, the
  rulings and what those two items change in them are
  `design/increments/roadmap_publication_garbage.md`.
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
  `_inputs_spelling` in `src/declare.jl` (§13.2).
- **The dotted face names of `trim_environment_walkthrough.md`** (D-511).
  The companion reads faces such as `"pwp.ω_dot"` and `"airflow.EAS"`. A
  face name is an identifier since D-511, so the head of such an address
  ends at the dot and no build exports the face. Under D-517 the reads
  become paths, as in `get_output("pwp", :ω_dot)`, or the faces take
  names joined by `_`. The companion's worked example is rewritten to one
  of the two.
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
- **A test that a cold process pays for its own model alone** (§9.7,
  D-289). The spec promises that the package image carries the generic
  machinery, so that a fresh session compiles its model's own methods and
  nothing else. `test/test_precompile.jl` checks less. Its child runs the
  workload itself, and its bound tells an image that carries the
  workload from a bare one. No test runs a model the image has never seen,
  so three kinds of fault are out of sight. The machinery may come to
  specialize on a user's types, which `test_build.jl`'s specialization
  counts pin at the mechanism. A user's model may reach a service or a
  shape the workload never does, such as a device, a pace, a trace, a third
  leaf type or another `Dual` width. And a session may be unable to use the
  image, where the user's own methods or another package invalidate it.
  The item is a child that declares component types of its own, as a
  user's file does, and a bound on the generic compilation it still pays.
  What to measure is open. A compile time follows the machine's load. A
  count of traced methods follows the compiler's inlining and the flags of
  the process that built the image. For a script that spelled the
  workload's calls, an image built under coverage left 21 where a plain one
  left 9.

## Deviations

What is built in a shape the spec's is not. Transactional: the commit
introducing a deviation adds its bullet, and the one retiring it deletes it.
Where the code's shape is coherent and the spec may be what moves, the call
is the user's; a ruling lands docs-commit-first, then the bullet retires or
the code conforms.
