# Roadmap: the API audit

What the API audit of `pending.md`'s work order covers, in two parts, in
this order. It follows the tutorial, which surfaces the names a user types
and the friction a user meets. `pending.md`'s bullet carries the state.

## The friction review

Every item below is ruled: fixed, documented, or declined with its reason.
A fix lands as a loose commit or as an increment of its own, and before the
exported-name audit, since it can add or rename a name, the messages pass
below excepted.

This list is the one home of the items and of each one's state. It was
collated on 2026-12-09 from the notes of the tutorial's increments, where
R17 of `roadmap_tutorial.md` had each one record its own, and each state
was checked that day against the tree at `2db29430`. The notes stay as
written and keep each item's detail. A new item is added here, in its area,
under the next number. A number is never reused.

Each entry ends on its sources. `1.4` is item 4 of increment 1's list:

- `1`: `20261118_tutorial_example/notes_tutorial_example.md`, section 5,
  nineteen items;
- `2`: `20261119_tutorial_pages/notes_tutorial_pages.md`, section 6, eleven;
- `L`: `20261121_tutorial_loose_change/notes_tutorial_loose_change.md`,
  section 4, one;
- `1b`: `20261127_tutorial_rates/notes_tutorial_rates.md`, section 6, seven;
- `3`: `20261130_tutorial_chapters/notes_tutorial_chapters.md`, section 5,
  thirteen, and `3.R`, the one the cold review added near the file's end;
- `4`: `20261201_tutorial_tracker/notes_tutorial_tracker.md`, section 9,
  eight;
- `P`: the second review pass,
  `20261209_tutorial_review/notes_tutorial_review.md`, by ruling.

### Open

Conditions, initialization and trim:

- **F1.** A PID's condition key changes from `x` to `s` with its tier.
  Shown by the continuous `x.u_int` condition on a `DiscretePID`, which
  chapter 4 shows refused. A `condition` method or an initial-value
  keyword for the controllers was sketched. Source 1.1.
- **F2.** A condition that writes a root input is refused once a parent
  feeds that input. Shown by reusing a root's condition after nesting the
  root. Source 1.9.
- **F3.** `trim!` requires `baseline` even when the problem writes the
  whole state and every root input. Shown by
  `trim!(sim, level_flight(); baseline = set())`. Source 2.6.
- **F53.** The library's components take their initial state in two ways. A
  `RateLimiter` and a `FirstOrderLag` take it as a parameter, `s0` and `x0`, and a
  controller through a condition. So `actuators(solution)` needs the trim to build
  the model, and `cruise(solution)` needs it again for the controllers. Source P, the
  reading of chapters 4 and 5.

Assembly and nesting:

- **F4.** An inner root must export a port only so that a later parent
  reads it. Shown by `piloted`'s `"plant/h" => "h"`. Source 1.8.
- **F5.** A face appears once across `input_wires`, so a keyword that adds
  a reader rebuilds the face's whole reader tuple. Shown by
  `cascade(; standby)`. Source 1.15.
- **F6.** A `Group`'s `children` has no accessor, and changing one wire of
  a copy rewrites that keyword's whole tuple. The rest of the item is
  fixed, as the settled list says. Source 1.5.

The library's components:

- **F7.** A hold controller's `engaged` has no default, so an
  always-engaged loop wires a `Constant(true)`. `DiscreteLQRTracker` with
  `hold` and `tracking` takes a flag per channel, through
  `Fn{Bool, SVector{2, Bool}}(engaged -> SVector(engaged, engaged))` and
  `Constant(SVector{2, Int8}(0, 0))`. Sources 1.2, 4.4.
- **F8.** The tracker's gains must be `SMatrix`es and `lqr` returns a
  `Matrix`, so the examples' `lqr_gains` ends on three conversions.
  Source 4.5.

Rates and the deployment:

- **F9.** A rate is written once per discrete child, and an entry of
  `sample_times` reads only off its source. Shown by seven entries of the
  form `Relative(sensor_multipliers.x)`, with nothing that reads back
  which constant an entry came from. The reason 1.14 gave for an entry per
  child, the silent default of 1.13, is gone. Sources 1.14, 1b.6.
- **F10.** A module constant cannot vary the rates by run, and `sensing`
  and `cascade` take no rate keyword. Shown by the probes that evaluated
  copies of both over a run-time knob. Source 1b.7, whose second half is
  Julia's.
- **F11.** The bound rates have no public reader. The pins read
  `sim.model.deployment.schedule.rows` and
  `build(model).structure.anchors`. Source 1b.1.
- **F12.** `show(::Simulation)` gives the deployment's one line, and the
  schedule needs `Deployment(build(model); …)`. Source 3.3.
- **F13.** An omitted `Relative(1)` cannot be told from a written one, in
  the schedule or in the build. Source 1b.2.
- **F14.** At a frame equal to the base tick, the log cannot tell a
  component at the base tick from a continuous one. Source 1b.3.
- **F15.** The deployment's `rate scopes` table lists the groups an entry
  of `sample_times` names, where the glossary defines a rate scope as the
  declaring assembly's `sample_times`. So nothing in the deployment says
  that `sensing` and `cascade` share the root's grid. Sources 1b.5, 3.R.
- **F16.** A deployment whose base tick comes from one `Absolute` entry lists
  anchors `A₀` and `A₁`, both `1//50`, for one anchor. Shown by the discrete pitch
  hold until R46 of `roadmap_tutorial.md`. Source 3.5.

Staged writes and stepping:

- **F17.** No write can be scheduled by time, so a write meant for a tick
  is staged one frame early. F40 is its other face. Source 1.11.
- **F18.** No call advances to an absolute instant and keeps the run open.
  `step!(sim; t_end = 5)` advances one frame and returns 1. Source 3.8.

Reading results and the log:

- **F19.** A run past `log_max` thins the log, and only the snapshot count
  shows it. Shown by the approach's long run and by the tour's 76 000
  frames. Sources 1.12, 4.7.
- **F20.** No public step count. The page writes `length(flight.t) - 1`,
  and every step end is a logged boundary, so `Δt_frame = 1` with
  `h_max = 1//10` logs 1201 snapshots where a reader expects 121.
  Source 2.5.
- **F21.** A `Series` has no value at a time. The page writes
  `flight.V[findfirst(==(t), flight.t)]`, which leans on exact floats at
  the frame tops. Source 2.7.
- **F22.** `series(a, …) == series(b, …)` is false for logs that are equal
  bit for bit. Source 3.9.

Printing:

- **F24.** `show(::Group)` prints the raw parametric type, about 10 KB
  for `flight_modes(solution, linearization)`. Sources 3.1, 4.6.
- **F25.** `Checkpoint`, `Trace` and `TerminationRecord` have no compact
  `show`. Source 3.7.
- **F46.** A `Model` prints as its type, on one long line, where a
  `Build`, a `Deployment` and a `Simulation` print a summary. Source P,
  R40 of `roadmap_tutorial.md`.
- **F47.** A `Deployment`'s first line prints four budgets and tolerances
  at their defaults and runs to 150 characters, where the simulation's
  summary prints the deployment without them. Chapter 1 shows the print
  and spends a sentence on the four. Source P, ruling 7 of chapter 1.
- **F51.** A `TrimReport`'s second line says "backend" for the solver, as
  in "backend: status converged, 4 iterations, 5 evaluations". The word
  is the implementation's, and chapter 2 says "solver". Source P, ruling
  12 of chapter 2.
- **F52.** A converged `TrimReport` prints the residuals twice, under
  `value` and under `committed`, and in the common case the two columns
  are equal digit for digit. Chapter 2 spends a sentence on the second.
  Source P, ruling 12 of chapter 2.

Checkpoints:

- **F26.** A checkpoint is refused on a model that only nests the old one
  under a prefix. Source 1.6.
- **F27.** A checkpoint's instant is only at `cp.state.t`. Source 3.13.

Diagnostics and messages:

- **F28.** Messages cite the design document's sections and the log's entries.
  The messages pass takes it. Source 2.2.
- **F30.** A `StepError` reads "replay!(sim2, trc; to_boundary = 3) then
  step!(sim2) reproduces it", with names the user never bound, and "the
  frame from boundary 3 (t = 4.0)" reads as if boundary 3 sat at 4 s.
  Shown by `fly(Δt_frame = 1)`. Sources 2.4, P.
- **F31.** Messages are verbose and lean on the design document's vocabulary.
  `DeploymentInvalid` reads "is/are unanchored", and the two
  `TapResolution` texts of chapter 4 use "unseedable by tier", "partials
  at any activation" and "the step map Φ" over 325 and 292 characters.
  `UninitializedInputs` ran to 269 characters until the pass's ruling 2
  cut its middle clause, and it still names "the condition given to
  `init!`" when `init!(sim)` was given none. The messages pass takes it.
  Sources 3.6, P.
- **F32.** `CheckpointMismatch` against another model prints whole path
  lists, 3365 characters. Source 3.12.
- **F33.** `@test_throws` cannot name the kind of a collected refusal, so
  tests catch the error and filter `diagnostics(err)`. Source 1.3.
- **F44.** Messages write a plural as `(s)`. `diagnostics.jl` has ten such
  sites, in `ClassMixed`, `FaceNameCollision` (two), `DeclaredNotProduced`,
  `ConditionNodeMisuse`, `UninitializedInputs`, `TrimProblemInvalid`
  (three) and `ReadSetMisuse`, and `sim.jl` has one, the tail's warning on
  suppressed occurrences. Some need their verb to agree too, as in "appear
  twice" and "in hand are", so a helper for the noun alone does not cover
  them. The messages pass takes it. Source P, ruling 3.

- **F48.** A missed input takes one reason on a read and three on a
  write. A read is `:undeclared` at every level since D-517. A condition's
  entry is `:unexported_face` at the root and `:no_input_face` below it,
  and `stage!` raises `:unknown_root_input`. Source:
  `20261211_selector_family/notes_selector_family.md`, section 4.
- **F49.** The read and write sides name a port and a face unevenly in
  what they print. `ConditionResolution` holds in `role` what
  `ReadResolution` holds in `declares`. A condition's `u` entry at a
  primitive prints "input face" beside a role that says port, and the
  `:internally_wired` tap message says "face" at a primitive's path.
  `signal`'s `:port_shape` gives `:signal` at a primitive where it gives
  `:assembly_face` at an assembly, and the wrong-side refusals carry no
  `declares`. Source: the same notes, section 4.

Naming and documentation:

- **F34.** `condition` is one name in two senses, the generic function and
  `TrimProblem`'s keyword, as `reads` and `trace` are. Source 2.9.
- **F35.** The status counts the loop as a writer. A simulation with no
  device prints `FrameworkStatus(2 writers, no occurrences, unpaced)`
  after a run. The two are the harness writer, the path behind `stage!`,
  and the loop, which writes no input and holds a record only for the
  diagnostics it reports. Chapter 8 reads the trace of the same kind of
  run and finds one writer, since the trace's schemas leave the loop out.
  Source P, ruling 4.
- **F36.** RedstoneExamples has no reference page, so `aircraft`,
  `level_flight` and `longitudinal_taps` take no link. Source 2.8.
- **F37.** A library name's bare `@ref` fails on a page whose module is
  `Redstone`, so the pages write `@ref Redstone.Library.Switch`.
  Source 3.11.

### Explained by the tutorial, and not yet ruled

The code is as it was, and a page written after the item now explains the
behavior. The review rules whether that is enough.

- **F38.** `step!` returns the full count when the stop falls in its last
  frame, so a staged loop polls `lifecycle`. Chapter 7 says how.
  Source 1.10.
- **F39.** One staged root input reaches a continuous reader and two
  discrete rates at three instants, with no warning. Chapter 6 cures it
  in the model with a latch. Source 1.16.
- **F40.** Staging at the stop time delays a discrete reader by up to a
  tick. Chapter 6 says so. Source 1.17.
- **F41.** A stateless leaf's tier comes from declaring an empty store,
  and `s_init(::Measurement) = nothing` reads like "no store". Chapter 5
  explains the declaration. Source 1.18.
- **F42.** Coordinating one mode flag across rates takes a latch in the
  model, at the cost of up to two ticks of the slowest rate. Chapters 6
  and 9 build it. Source 1.19.
- **F43.** A derived base tick prints exactly like a passed one. Chapter 4
  said that the framework derived it, and since R46 of `roadmap_tutorial.md` it
  passes the tick, so no page explains a derived one. Source 3.4.

### Settled before the review

These need no ruling. Each was settled after its notes were written, or
its own notes rule it out.

- 1.4, `series` refuses `get_state`: settled design, since a snapshot
  carries no store (D-261).
- 1.5, in part: `2b77bcd0` gave `Group` a copy constructor that carries
  every field a keyword does not replace (D-473), so a group is no longer
  rebuilt by hand and no declaration is dropped. F6 is the remainder.
- 1.7, nesting a root rewired each root input by name: `4907ebb3` lets a
  wire keyword take a function of the `Group`, and `approach` writes
  `input_wires = g -> input_passthrough(g, "vehicle"; prefix = "")`.
- 1.13 and 1b.4, unlisted discrete children ran at the frame rate
  silently: `7137d984` binds `Δt_base` from the keyword or the anchors
  and refuses otherwise (D-484).
- F23, one read set could not mix a mounted face with root-level
  selectors: D-517 gives every selector a path, and `0a36bbac` builds it,
  so an inner group's face reads as
  `get_output("sensing/air_data", :h_meas)` beside any other read.
  Sources 3.2, 3.10.
- F29, `DiagnosticError` opened with "1 diagnostics" when it carried one:
  the user approved the fix on 2027-01-01, ahead of the messages pass.
  Sources 2.3, P.
- F45, `Deployment` took a `Build` alone, where `Model` and `Simulation`
  take a root too: `b180d421` gave it the root's form, which calls `build`
  first, by R43 of `roadmap_tutorial.md`. Source P.
- F50, the refusal of an adaptive algorithm with no floor offered a sample
  value that could pass for a recommended one: D-587 gives the floor a
  default, and the refusal is gone. Source P, ruling 9 of chapter 3.
- 2.1, no compact `show` for `Simulation`, `Series` and `TrimReport`:
  `23458b8f`.
- 2.10, a `Linearization`'s matrices indexed by position: `23458b8f`
  added `labeled` through a ComponentArrays extension (D-475).
- 2.11, `flight.columns.V`: `23458b8f` reads a column as a property
  (D-474).
- L.1, `lqr_gains` took its weights by position: `847a50ae` takes them by
  name, in the example.
- 4.1, a staged write that does not convert was dropped: `850274ae`
  refuses it at the caller (D-492).
- 4.2, `run!` zeroed the account of the run it continued: `60d27148`.
- 4.3, a cycle through `Select` classed `:artificial`: `c43bef0a` dropped
  the verdict (D-493).
- 4.8, a rate limiter at the base tick behind a slower controller made a
  limit cycle: a trap of modeling and not of the API, by its own notes.

### The messages pass

The friction items on the texts of diagnostic messages are fixed together,
in one pass over every message, kind by kind. It takes F28, F31 and
F44. F30 and F32 are message texts too, and the review rules whether
they go with it. F48 and F49 are matters of reasons and payload names, and the
review rules whether they are evened out there.

- For F28 it drops each reference to the design document or the log, or replaces
  it with a pointer into the documentation.
- For F44 it gives each noun its number by the count in hand, and its verb
  where the verb must agree.

Messages are presentation (D-058), and only `test_diagnostics.jl`'s
rendering testset pins their text.

The pass lands after the exported-name audit, whose renames reach the
messages too. It is the one friction fix that does not land before the
names.

## The exported-name audit

The export list is to be decided deliberately rather than by accident, and
until the audit runs the module exports nothing (D-226). The audit is a
full-surface sweep under the four-class naming convention (§8.1, D-144):
every API name is exported, renamed or left unexported. It also settles
which fields are public, since `Model`'s docstring lists every field, `exec`
and `frame_diag` included, while `Deployment` and `Schedule` list none and
tests read `deployment.h`, and no doc lists the fields of `KindCounts`, which
`WriterStatus` exposes (CV11a-004 of
`design/reports/20261124_doc_conformance/ledgers/user_rows.md`), nor those of
`TraceBatch`, the record of `Trace.batches` (CV7a-038 there). It comes after the library has added its names;
the examples are a package of their own and add none.

Three things wait on it. The descriptor writer's `@ref` pass targets exported
bindings alone, so it rewrites no link until the audit exports some (§13.9,
D-467). And `docs/make.jl` lists `modules = [Redstone]`, so
`checkdocs = :exports` checks nothing in `Redstone.Library` even then, until
the list names it. And every `jldoctest` block of a docstring opens on
`import` lines for the names it uses. Once the audit exports a name, each
block drops it from its imports, and drops a line left empty or a `using`
line the export makes redundant, under rules 41 and 51 of
`design/rules/docstring_rules.md`. The blocks still pass with the stale
lines, so only that sweep finds them.

- **The extension-only surface**, where *unexported* is preferred. It has
  three parts: the declaration and stage family of the import list (§8.1),
  the larger half, settled on every component file's first line; the
  binding interface `claims`/`reads` (§11.6) with the side traits
  `is_input`/`is_output`/`is_greedy`, `map_input`/`map_output` sitting
  outside the question as loop-idiom conventions the framework never
  calls; and the device contract `init!`/`loop`/`shutdown!`/`unblock!`,
  extended by `import` or qualified name, `Base.show`-style. A fourth
  joined it with D-507: `probe_value`, the method an author writes for a
  struct root input, is in neither Appendix A, Appendix B nor the API
  page and has no docstring. The docstring of `u_types` tells the user to
  define it, with no link.
- **The operator side.** `condition`, `set`, `at` and `combine`
  (§14.2) are generic names that share a namespace with user domain code,
  and whether the condition algebra ships behind a submodule is the
  packaging question.
- **What Appendix B's rewrite left for the audit.** B lists the names
  the examples import, and some names no sentence of the design document spells:
  `logged(sim)`, `termination(sim)`, `port(snapshot, path, name)`, the
  `Simulation` forms of `port`, `state` and `modes`, and `Model(build)`
  and `Model(root)`. `reads` is both the binding trait `reads(b)` and the
  read-set constructor `reads(; selectors...)`, one name in two senses.
  And D-226 makes a name public by standing on B, so a diagnostic kind is
  public only where B names it; whether Appendix C's kind set is public
  as a whole is the audit's to settle.
- **The `public` list.** The user ruled on 2027-01-01 that the API page
  defines what is public, and the rewrite of Appendix B amends D-226 to say
  so. Once the names are settled, the module declares them with Julia's
  `public`, which exports nothing. Documenter's `checkdocs = :public` then
  reports a public name that the docs leave out. It does not catch a listed
  name that the code leaves unmarked, so a test of ours compares the two.
- **`StepError`** (§13.4). The docstrings of `init!`, `step!`, `overlay!`,
  `restore!`, `trim!` and `linearize` tell the user that a throw of model
  code arrives as one, with no link, since the API page does not list it.
  Of the exceptions a user meets, the page lists `LoopError` alone, and
  `DiagnosticError` is absent too. The audit settles whether `StepError` is
  public, and which of its fields. Its docstring names the fields and not
  the rule that a diagnostic thrown inside the step arrives as the `cause`,
  which is what lets a test match `StepError{Kind}` (D-221, D-225).
- **Six boundary cases** the convention does not settle are flagged for
  the sweep, none a defect of its list:
  - `input_faces`/`output_faces` (§13.3), build primitives named by nouns
    where class (4) asks for plain verbs, mitigated by being
    framework-facing; the pun on the `_types` declarations that D-144
    flagged went with their rename to `u_types`/`y_types` (D-267);
  - `loop` (§11.6), a mutating task body spelled as a bare noun among its
    verb-`!` siblings `init!`/`shutdown!`/`unblock!`; with `run!` taken
    and the "loop body" prose entrenched, it needs the whole-surface view;
  - the bare-noun accessors `trace(sim)`, `latest(sim)`,
    `binding(handle)`, `phase_bodies(sim)`, value selectors outside class
    (2)'s `get_` rule; `trace` is the sharpest, its kill-switch
    `trace = false` and post-run accessor `trace(sim)` being one name in
    two senses, the overload pattern D-122 and D-144 retire;
  - whether class (1) needs an explicit exemption for predicate traits
    (`is_input`, `is_greedy`);
  - `labeled` (§14.10, D-475), a participle where every class asks for a
    noun phrase or a verb; it converts a `Linearization` to its labeled
    form and mutates nothing;
  - `resolve_terminal(assembly, path)` (§13.3), which the section describes
    beside its three normative primitives and Appendix B omits. No file
    under `src/` or `examples/` calls the two-argument method, and three
    assertions of `test_assembly.jl` do. Whether a declaration body or a
    tool needs it decides whether it joins the API page or goes.
