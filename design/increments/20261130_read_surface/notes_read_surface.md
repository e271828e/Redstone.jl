# Notes: the read surface

The increment that renames two selectors and the value read `port`, gives
`gather` a form that evaluates a selector on a source, gives the value
reads a leaf address, and moves the tutorial's first three chapters to a
bare primitive. The user ruled all of it in one conversation on 2026-11-29
and 2026-11-30, which began as a question on the tutorial's first chapter.
The item is the first bullet of `../../pending.md`. This file holds the
state reached, the rulings with their reasons, the positions dropped, what
is open, the findings behind the rulings, and the handover. When the
prototype settles it takes the record sections of
`../../rules/brief_rules.md`'s template, and a brief is drafted from the
prototype if the stages of section 6 stand.

## 1. The state on 2026-11-30

- Nothing is built. No prototype has run, no worktree exists, and no
  spec or log text is written. Section 11 holds what changed after this
  section was written.
- Three commits of this session came before this file, local and not
  pushed, all to `pending.md`: `d6a9c205`, `c8db63bd` and `48833670`. The
  commit that adds this file replaces their bullet with one that points
  here. Another session committed to the tutorial between this session's
  commits, `c3ead6e7` and `b8f19950`, which section 7 covers.
- The session ran seven read-only probes against the real tree, in the docs
  environment. They sit beside this file (section 9). Every figure in
  section 7 is theirs, so each is a session figure and none is the
  prototype's. `increment_rules.md` wants the record's figures from the
  prototype, which repeats them.
- The session wrote this file at about 290k tokens of context, against
  the coordinator's stop of 450k.

## 2. The user's rulings

Each is the user's, made in conversation, with the reason given at the
time.

1. **The path selectors keep their path argument** (2026-11-29).
   `get_state`, `get_deriv` and `get_output` take a path, and `""` names
   the level a read stands at. A side-by-side comparison over six
   scenarios showed the path argument reads better for a flat query over
   several components, for a single read, and beside the value reads. The
   mounted form, which reads better for one component with many leaves,
   exists today through `at` on a read set. The user found `""`
   acceptable.
2. **The selector family** (2026-11-30).

   | Today | Ruled | Reads |
   |---|---|---|
   | `get_state(path, leaf)` | unchanged | a primitive's state |
   | `get_deriv(path, leaf)` | unchanged | its derivative |
   | `get_output(path, leaf)` | unchanged | a primitive's output port |
   | `get_input(leaf)` | `get_input_face(leaf)` | an input face of the level |
   | `get_face(leaf)` | `get_output_face(leaf)` | an output face of the level |

   The three path selectors read data a primitive stores. `get_output`
   reads outputs only, so the name is exact. `get_input` and `get_output`
   looked like a pair and were not one, and `get_face` sounded two-sided
   while it read output faces only. The suffix now marks the pathless
   selectors of the contract, and the names sit beside `input_faces` and
   `output_faces`. No name is reused.
3. **The family stays at five.** `get_face` is not folded into
   `get_output` (2026-11-29).
4. **`port` is renamed `signal`** (2026-11-30), on a model, a simulation
   and a snapshot. What it reads is a cell: a primitive's output or a root
   input, and an assembly's output face stands for one. The name is the
   natural one for a reader coming from Simulink. `cell` was the
   alternative.
5. **The word `signal` keeps one meaning in the repo.** The library's
   helper `signal(u)`, the examples' port named `signal` and the two test
   helpers' argument named `signal` are renamed, and the glossary gains an
   entry for "signal".
6. **`gather` evaluates a selector or a read set on a source**
   (2026-11-30): `gather(source, selector)` and
   `gather(source, read_set)`, on a simulation, a model or a snapshot,
   through the one read resolver. A read set returns its labeled values.
7. **`signal` and `state` take a leaf address** (2026-11-30).
   `state(source, path, leaf)` is `get_state(path, leaf)` evaluated now.
   `signal`'s address starts with a name the signal table holds at that
   path, and its steps walk into the value.
8. **`signal` keeps its reach.** It reads by path whatever cell the table
   holds, and it mirrors no selector. It is not narrowed to a primitive's
   outputs. The docstring states the rule.
9. **The usage rule**, for the docstrings and the user guide. `signal` and
   `state` are for looking at one value, however deep its path. `gather`
   is for evaluating selectors: several values in one call, a read set
   already in hand, such as a trim problem's or a tap set's, a read no
   value read makes, such as a derivative or an inner assembly's input
   face, and reads under a shared prefix, which a mount states once.
10. **No value read merges with its selector** under one function name.
    The user dropped the idea completely.
11. **The tutorial's first chapter runs the bare primitive**
    (2026-11-30), and `Group` arrives in chapter 4, where there is a
    controller to wire. The wrapper gave the reader no visible reason,
    and the page never said that a primitive may be the root. This
    supersedes R23 of `../roadmap_tutorial.md` on the group, and rows 1
    and 4 of the arc.
12. **All of it lands as one increment, at once**, and the rulings are
    recorded here and not in a brief written ahead of the prototype.

## 3. The session's readings, confirmed

Each was the session's proposal, and the user confirmed them all on
2026-11-30, with the bullet's place at the head of the work order.

- **The three small names.** The helper becomes `data_input(u)`, the
  examples' port becomes `truth`, and the test helpers' argument becomes
  `column`. All three are free where they would land.
- **The glossary entry's draft.** "**signal** — the value a cell holds: a
  primitive's output, or a root input. An output face of an assembly is
  another name for the signal behind it. A wired input carries a signal
  and is none itself. `signal(sim, path, name)` reads one." It is to be
  checked against `../../rules/spec_rules.md` when written.
- **The renames are ordinary ones.** No name is reused, so
  `../../rules/log_rules.md` rule 2 applies as it stands: the spec and the
  companions are swept, the log keeps its vocabulary, and the entries the
  rename touches are annotated.
- **The internal types follow**: `GetInput` to `GetInputFace` and
  `GetFace` to `GetOutputFace`.
- **Chapter 1 reads its outputs with `get_output("", :V)`**, which grows
  into `get_output("plant", :V)` in chapter 4 with no change of selector.
  The pathless `get_output_face(:V)` would put the word "face" in the
  first chapter.
- **The value reads walk their steps as data.** A value read resolves one
  selector through the shared resolver and builds no compiled reader, so
  it compiles nothing per read.
- **`modes` gains no selector.** A store selector is refused wherever the
  source is a snapshot, so only trim's reads and `gather` on a live model
  could use it, and a mode's history in the log is served by publishing
  the mode as an output port.
- **Two log entries**: one for the renames, one for `gather` on a source
  and the leaf address.

## 4. The positions dropped

These feed the log entry's rejected list.

- **A pathless form of the path selectors for a `Symbol` leaf**, as in
  `get_state(:V)`. A lone string already means a path with the leaf left
  out, so the form could take no address with a step, such as `"q[2]"`,
  and a `Symbol` and a string would stop being interchangeable in that
  position.
- **Selectors relative to their level, with `at` the one carrier of a
  path**, as conditions are. It reads worse for a flat query over several
  components and for a single read, it breaks the parallel with the value
  reads, and it changes about 260 call sites.
- **`get_face` folded into `get_output` through an assembly's path.**
  D-406 rejected it for the selectors, a face's type and tier being its
  producer's.
- **`get_port` for structure and `get_output` for the contract**, the
  first arrangement. It reused a name in another sense, which needed a
  rename in two steps, a sweep of the log and an exception to log rule 2.
  `get_port` also suggested input ports, which no selector reads.
- **A `get_face` reading either side.** A primitive below the root may
  share a key between its two contracts (D-210).
- **`state` merged with `get_state`, and `port` with its selector**, by
  dispatch on the first argument. A forgotten simulation would return a
  selector in place of an error.
- **`port` narrowed to what its selector reads.** With no selector
  sharing its noun the reason went, and about 113 test calls read a root
  input or a face through it.
- **`cell` as the new name of `port`.** It is the spec's exact term, and
  the less familiar word.
- **The tutorial's group kept, with a sentence saying a primitive may be
  the root.** The chapter stays heavy and explains the group by a chapter
  the reader has not seen.

## 5. The seven points, ruled

The seven points the session raised as open. The user ruled points 2 and
7 outright on 2026-11-30 and accepted the session's recommendation on
every other the same day, the reading of a relative in point 2 included.
Nothing is open on the design.

1. **An empty address at a named store or contract.** Whether it reads
   the whole of it in both families, so that `get_state(path)` returns
   what `state(source, path)` does. Today the selector refuses it (D-437,
   D-438), and `state` returns the whole state. **Ruled:** it stays out of
   the increment. It reverses a refusal the log chose,
   each reader would need its own rule for a value that is not a leaf, a
   whole contract needs a new kind of compiled entry, since each port has
   its own cell, and nothing in the increment depends on it. It turns a
   refusal into a value, so it can land later without breaking a call.
2. **`port`'s relatives. Ruled:** every relative found during the
   increment takes the new noun. The session reads a relative as a name
   whose `port` means the value read, such as the internal `port_addr`
   and the examples' test helper `logged_port`. `port_views` and
   `PortView` are not relatives: they describe a build's ports and faces,
   inputs included, and keep their names.
3. **What chapter 1 ends at. Ruled:** `Longitudinal` itself, with
   `aircraft()` leaving the examples. A function that only
   returns `Longitudinal()` is the kind of wrapper the chapter is
   dropping. The tutorial's index then says each chapter ends at a name
   of the examples package, and the inspector's fixture script changes
   one import and two calls at its pin bump.
4. **How `gather(source, read_set)` runs. Ruled:** by the same walk as
   the value reads, one selector at a time, with no compiled
   reader. The compiled reader pays a compile per new label set and earns
   nothing on one evaluation. A test pins the walk against the compiled
   reader on one read set, so the two paths cannot drift.
5. **A derivative at rest. Checked: a simulation at rest holds none.**
   `probe_deriv_at_rest.jl` reads the derivative buffer against `x_deriv`
   called on the state and inputs of that instant. After `init!` the
   buffer is all zeros. After a `step!` or a `run!` it holds the last
   stage's derivative, which differs from the current one in the sixth to
   eighth digit. After a second `init!` it still holds the first run's.
   So `gather(source, get_deriv(...))` cannot read the buffer as it
   stands, and ruling 9's example of a derivative falls. **Ruled:**
   `gather` on a simulation or a model refuses `get_deriv`, and the
   derivative stays a read of trim and linearization, which evaluate
   before they read. The alternative rejected is an evaluation inside
   `gather`: `evaluate!` on the live model moves its cursor and
   clears its fresh-table flag, and a scratch model is heavy for a read.
6. **What `signal` and `state` refuse with. Ruled:** `PathResolution`
   for a path naming no component, as today and as the
   selectors' path walk gives, and `ReadResolution` for every other
   refusal: an unknown name, a name left out, a bad step. It replaces
   D-440's `ArgumentError`. `ReadResolution` requires a label today, and
   a value read has none, so the label becomes optional and the message
   gains a form without it.
7. **The refusal of `get_output` at an input port. Ruled:** it names
   what feeds the port, if that is not cumbersome. It is not: the
   resolver holds the build, `_face_producer` already finds the producer
   for `get_input`'s refusal, and the change is one branch in
   `_resolve_selector` for `GetOutput`, a new reason with its message, a
   line in Appendix C and two tests. `signal` on a simulation or a model
   gets the same. `signal` on a snapshot cannot, a snapshot holding a
   layout and no structure, and keeps the plain refusal.

## 6. The order of the work

The docs land first, as their own commit: the log entry or entries, the
spec's text in §7.3, §11.2, §14.4, §14.7, §14.9, §14.10 and Appendix B,
and the glossary's entry for "signal" and its entry on the two kinds of
read. The tutorial's ruling is already in `../roadmap_tutorial.md`, as
R29. Then three stages, each separable:

1. **The renames.** The two selectors, `port`, the three small names,
   mechanical throughout.
2. **`gather` on a source and the leaf address.** New code in
   `src/readers.jl`, `src/model.jl`, `src/sim.jl` and `src/dataplane.jl`.
3. **The tutorial.** Chapters 1 to 3, `aircraft()`, `level_flight()` and
   `longitudinal_taps()` in the examples with their testsets, and section
   2 of `../../companions/longitudinal_aircraft.md`.

The renames go first so that the pages are rewritten once, with the final
names.

The inspector waits. The user proposed on 2026-11-30 that its side wait
for the first pin bump after the inspector's release, and nothing found
speaks against it: the inspector pins the core at `ecae8cb9`, a commit
older than this increment, and its fixtures are generated from the pinned
core, so nothing here reaches it until the pin moves. Section 7 lists what
that bump meets.

## 7. Findings

Session figures, from the probes of section 9 and from greps at the tip.
The prototype repeats each before it enters the record.

**A primitive as the root** (D-208).

- Chapter 1's flight from the bare `Longitudinal()` equals the grouped
  model's, bit for bit, with the condition written as one
  `set(x = ..., u = ...)`.
- The trim gives the same solution and the same state, and the
  linearization the same `A`, `B` and `C`, bit for bit.
- With the group deferred, the pages of `b8f19950` take `""` in 17
  reads: 4 in chapter 1, 5 in chapter 2 and 8 in chapter 3. Their 4
  `at("plant", ...)` lose the path, and their 8 `aircraft()` become
  `Longitudinal()`.
- `get_face(:V)` and `get_output("", :V)` are the same read at a primitive
  root, and `at("plant", reads(V = get_output("", :V)))` on the grouped
  model equals `get_output("plant", :V)`.

**What each read accepts**, on a loop nested one level down.

| Read | Result |
|---|---|
| `port(sim, "inner/plant", :y)`, `get_output("inner/plant", :y)` | the plant's output |
| `port(sim, "inner", :y)`, `port(sim, "", :out)` | the same cell |
| `get_output("inner", :y)`, `get_output("", :out)` | refused, the path names an assembly |
| `get_face(:out)`, `at("inner", reads(a = get_face(:y)))` | the same cell |
| `port(sim, "", :ref)`, `get_input(:ref)` | the root input |
| `at("inner", reads(a = get_input(:ref)))` | the root input |
| `port(sim, "inner", :ref)` | refused, `inner` has no port `ref` |
| `at("inner/ctl", reads(a = get_input(:meas)))` | refused, `meas` is fed by `inner/plant/y` |
| `get_output("inner/ctl", :meas)`, `port(sim, "inner/ctl", :meas)` | refused, no output port `meas` |
| `get_face(:ref)` | refused, `ref` is an input face |

**How `port` reaches storage.** `port_addr` looks `(path, name)` up in the
layout's dictionary, and `gather_cell` loads the value from the store.
`cell_layout` in `src/build.jl` gives a cell to every output port of
every primitive and to every root input, and enters every output face of
an assembly as a copy of its producer's address. No input below the root
has an entry.

**Compile cost**, first calls on the tutorial's aircraft, one run.

| Read | Time |
|---|---|
| `port`, first call | 14.8 ms |
| `port`, later calls | 0.01 ms |
| the compiled reader, first read set | 18.1 ms |
| the compiled reader, another leaf under the same label | 0.02 ms |
| the compiled reader, a new label | 2.6 ms |
| the compiled reader, two leaves under new labels | 4.1 ms |
| resolution alone, after the first | 0.02 ms |
| a step walk with the chain as a value | not measurable |

`increment_rules.md` wants compile latency through the real entry point,
in a fresh process with `--startup-file=no`. The probe ran in a fresh
process with the user's startup file, and it called the internal
`_compile_reads` and `gather_reads`.

**The scope**, by word-bounded grep at the tip.

| Name | `src` | `test` | `examples` | `docs/src` | spec | code map | companions | log | increments | reports |
|---|---|---|---|---|---|---|---|---|---|---|
| `get_input` | 21 | 109 | 11 | 5 | 19 | 3 | 7 | 26 | 255 | 369 |
| `get_face` | 23 | 86 | 2 | 1 | 24 | 3 | 26 | 40 | 184 | 262 |
| `GetInput` | 16 | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 31 | 44 |
| `GetFace` | 14 | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 29 | 48 |

- Calls to `port` on a named source: about 538 across `src`, `test`,
  `examples` and `docs/src`, by a pattern that needs a recount. Of these,
  113 pass `""`, all in `test/`, and about 49 read a snapshot.
- `README.md:98` calls `port`. `docs/src/index.md` is the docs build's
  copy of the README and is not tracked.
- The helper `signal(u)`: 2 definitions and 16 calls in `src/library.jl`,
  and `design/code_map.md:810`.
- The port `signal`: `examples/src/longitudinal.jl` lines 189, 198, 200,
  216, 220 and 225.
- The argument `signal`: `examples/test/utils.jl:16` and
  `examples/test/test_longitudinal.jl:117`.
- `get_input_face`, `get_output_face`, `data_input` and `truth` occur
  nowhere in the repo.
- Twenty log entries name `get_output` or `get_face`: D-095, D-098,
  D-124, D-125, D-129, D-144, D-199, D-206, D-271, D-272, D-276, D-277,
  D-406, D-407, D-409, D-414, D-418, D-436, D-437 and D-486. D-095 chose
  the family's spellings and D-144 argues from the name `get_face`. The
  entries naming `get_input` are not yet listed.

**The inspector**, at its pin `ecae8cb9`. Its Julia code calls no value
read and names no selector, so the renames break nothing there. The pin
bump that takes this increment meets four things, the first two routine:

- 21 of its 25 fixtures under `frontend/fixtures/` embed `Group`'s
  docstring, which cites `port(sim, "plant", :y)` at
  `src/assembly.jl:875`. The bump regenerates them.
- 2 fixtures hold the examples' port name `signal`, which becomes `truth`.
- `scripts/fixtures.jl` imports `aircraft`, `level_flight` and
  `longitudinal_taps` from the examples, trims and linearizes on
  `aircraft()`, and writes the fixture `aircraft` from it. Stage 3 changes
  all three, so the fixture becomes a primitive root or its source goes,
  by open point 3. Ten of the frontend's test files name that fixture.
- `frontend/src/lib/help.ts:105` maps the Simulink word "signal" to the
  core's "port". The core's glossary gains "signal" as a term of its own,
  so the row wants a second look.

**The tutorial's rewrite by another session**, on 2026-11-30, while this
one ran. `c3ead6e7` replaced chapters 1 to 3 with a rewrite made from the
roadmap's rules, and `b8f19950` pinned their numbers in
`examples/test/test_longitudinal.jl`. No file of theirs is one of this
session's. Four things follow for this increment:

- The rewrite keeps the group in chapter 1, because the roadmap still
  carries R23 and ruling 11 is recorded only here. Any session that works
  from the roadmap will do the same until the docs commit lands the
  ruling there.
- Chapter 1 now has a section "A name for the plant", which says "The
  aircraft could be the whole tree. You wrap it in a group all the same",
  and gives the path as the reason. So the reason recorded under ruling
  11, that the page never said a primitive may be the root, describes the
  page before the rewrite. The rewrite is the alternative section 4 lists
  as dropped, the group kept with a sentence. The user confirmed on
  2026-11-30 that ruling 11 stands against the new page: the rewritten
  chapters are updated as the old ones would have been. The ruling is R29
  of `../roadmap_tutorial.md` since the commit after `dd7b8435`.
- The other session is closed, so no arc runs beside this one.
- Stage 3 rewrites part of that fresh work: the section above, the
  conditions under `at` and `combine`, every `"plant"` path and every
  `aircraft()`. The numbers the new pins hold survive, since the bare
  primitive gives the same flight, trim and linearization bit for bit.
- The new pins call `logged_port` and `aircraft()`. `examples/test/` now
  holds 37 uses of `logged_port` and 9 of `aircraft()`, which stages 1
  and 3 change.

## 8. The records the work touches

- The spec: §7.3, §11.2, §14.4, §14.7, §14.9, §14.10, Appendix B, and the
  glossary's entries for the two kinds of read and for the signal table,
  beside the new entry.
- The log: an entry for the renames, which supersedes D-095's spellings
  in part, and an entry for `gather` on a source and the leaf address,
  which amends D-440. Annotations under the entries the renames touch.
- `../../code_map.md`, `../../companions/longitudinal_aircraft.md` and the
  other companions that name `get_face`, and `../roadmap_tutorial.md`.
- `../../pending.md`: this increment's bullet, retired at the close.
- The frozen reports and increments keep the old names.

## 9. The probes

Beside this file, each with its command in its header. They ran against
the real tree while no agent ran on it.

- `probe_bare_root.jl`: chapter 1 on the bare primitive.
- `probe_bare_trim.jl`: the trim and the linearization on it.
- `probe_faces.jl`: the reads of section 7's table on the nested loop.
- `probe_input_ports.jl`: a primitive's input port through each read.
- `probe_address_table.jl`: the layout's dictionary, printed.
- `probe_compile_cost.jl`: the first-call timings.
- `probe_deriv_at_rest.jl`: the derivative buffer at rest against `x_deriv`.

## 10. The handover

A successor reads this file, the bullet and the rules, never the
transcript. The design is settled: sections 2, 3 and 5 hold every ruling,
and section 4 the positions dropped. Sections 11 to 16 hold the night of
2026-11-30, which the user delegated. Section 16 is the handover: the
state at its end, what waits for the user, and the order of the landing.
Section 17 holds the user's rulings at the wrap-up. It reverses ruling 7,
closes what section 16 left waiting, and replaces the order of the
landing.

## 11. Delegated overnight on 2026-11-30

The user asked for the docs commit to be drafted and shown before it is
committed, then for the prototype, and delegated the night
(`../../rules/increment_rules.md`). Every ruling the coordinator makes from
here is recorded below with its reason. Nothing is pushed, and the
coordinator reverses none of the user's rulings of sections 2, 3 and 5. A
finding that contradicts one stops the run at that stage.

**The docs draft is not committed to master.** The user has not seen it,
so it waits. It sits in three places, the same text in each:

- uncommitted in the real tree, in `design/spec.md` and `design/log.md`,
  where `git diff` shows it;
- as `/Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface_docs_draft.patch`;
- as the scratch commit `8293a7fb` at the base of the prototype's
  worktree, made with the post-commit hook off. That commit never reaches
  master. When the user approves the draft it is committed on master from
  the real tree, with whatever the review changes.

The battery is green on the draft, and `linkify.jl` is a no-op on re-run.
`audit_fragments.jl HEAD` reports two lost code spans, in D-276 and D-418.
Both are spans the tool pairs across a paragraph break on an unbalanced
backtick, cut by the annotation inserted there. No real span is lost.

**What the draft holds.**

- The log: D-487 for the renames, D-488 for `gather` on a source and the
  leaf address, and a dated annotation under each of seventeen ratified
  entries: D-095, D-098, D-124, D-125, D-129, D-144, D-206, D-272, D-276,
  D-277, D-317, D-406, D-407, D-414, D-418, D-437 and D-440.
- The spec: the two selectors and their holder types renamed in every
  section that names them; in §14.4 a paragraph on the path selectors and
  the face selectors, the refusal of `get_output` at an input port, the
  source rule widened to a model at a settled boundary, and a new
  subsection "Reads evaluated by hand"; a paragraph in §11.2; Appendix B's
  value reads and `gather`; Appendix C's `ReadResolution`.
- The glossary: the new entry *signal*, and the entries for the signal
  table, the selector and the leaf address touched. The entry on the two
  kinds of read takes the rename alone.

**The coordinator's rulings while drafting**, none ratified by the user.

- **C1. §7.3 takes no edit.** Section 6 lists it, but §7.3 holds no text on
  the value reads. Appendix B and D-440 cite it for the stores `state` and
  `modes` read, and that citation stands.
- **C2. The new text lives in §14.4**, as its third part. The selectors
  are defined there, and the value reads had no body text anywhere, only
  Appendix B's bullet.
- **C3. The two new reasons are `:input_port_not_output` and
  `:deriv_at_rest`.** The first sits beside the existing
  `:input_face_not_output`, the refusal of an input face read as an output
  face. The second uses this file's own words for point 5. The spec needs a
  name before the prototype runs, and a later docs commit can change either.
- **C4. The head of `signal`'s address is matched, not parsed**, by the
  rule D-418 gives the face selectors: the longest name the table holds at
  the path that is a prefix of the address and is followed by the end, a
  `.` or a `[`. An assembly's path and the root hold face names, which may
  contain a dot, and one rule for every path is simpler than two. The
  prototype confirms it or reports the alternative.
- **C5. The annotated entries are the ratified ones whose Position names a
  renamed name**, with D-317, D-407 and D-440 for `port`. An entry that
  names one only in its Rationale or Rejected list keeps no annotation, the
  current name being one spec read away (`../../rules/log_rules.md`, rule
  2). The superseded D-271 and D-436 take none.
- **C6. D-487 supersedes D-206 in part, beside D-095.** D-206 chose
  `get_input`. Section 8 names D-095 alone.
- **C7. The companions and the code map are swept in stage 1**, with the
  code, and not in the docs commit, which section 6 scopes to the log, the
  spec and the glossary.
- **C8. The log carries no compile figure.** Section 7's timings are
  session figures taken through internal helpers with the user's startup
  file. D-488's Rationale states the argument without them and cites the
  derivative probe by path.
- **C9. The stages stay separable in the prototype.** The prototyper saves
  the worktree's diff after each stage, so a brief can be drafted from the
  prototype and one builder take each stage, or the whole patch land at
  once, as the user prefers.

**Left open for the user.**

- **The first-use rule for "signal".** The word is now a glossary term,
  and `../../rules/spec_rules.md` asks for a gloss and a link at a term's
  first use in every section. The spec uses the word in about forty
  sections. The draft links it in §11.2, §14.4 and Appendix B, which the
  battery accepts. The sweep of the other sections is not done: it is
  either a follow-up docs commit or a ruling that the plain word needs no
  link.
- **A tap set under `gather`.** Ruling 9 names "a trim problem's or a tap
  set's" read set. A tap set is three selector lists and no `Reads` value,
  so the draft's usage paragraph names the trim problem's alone. The
  prototyper reports what `gather` on a tap set's list would cost and
  builds none of it.
- **"Value read" as a term.** The spec now uses it in §14.4 and both
  appendices with no glossary entry. The coinage rule would give it one.

**The scratch**, all under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`:

- `read_surface`, the prototype's worktree, detached at `8293a7fb`, the
  root `Manifest.toml` copied in. Its `git diff` is the increment's patch.
- `read_surface_docs_draft.patch`, the docs draft.
- `read_surface_prototype_notes.md`, the prototyper's notes, and
  `read_surface_stage1.patch` to `read_surface_stage3.patch`, the
  worktree's diff after each stage, as the prototyper writes them.

The prototyper is a high-tier agent launched by the session
`redstone-jl-8c`, and it answers that session alone.

## 12. The prototype's first report, and the coordinator's rulings on it

The first prototyper reported on 2026-11-30 at about 400k tokens, its
worktree's diff saved. Its notes hold every command and figure:
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface_prototype_notes.md`.

**The state it left.**

- Stage 1, the renames: green. Gate 11 099 of 11 099, the examples'
  runner 225 of 225. `read_surface_stage1.patch`, 50 files.
- Stage 2, `gather` on a source and the leaf address: green. The first
  gate read 11 128 passed and 31 errored, all from one test helper that
  read the snapshot's removed field. After the fix the errored files and
  the readers group read 7 717 of 7 717, and the examples 225 of 225.
  `read_surface_stage2.patch`, cumulative. The full gate was not run again
  after the fix.
- Stage 3, the tutorial: not started. The Documenter build has not run.
- Five mutants ran on the readers file and all went red. The mutants on
  `model.jl`, `dataplane.jl` and `diagnostics.jl` did not run.

**Its readings, R1 to R9, with the coordinator's ruling on each.** The
user was away. None is ratified. All stand as built except where a
ruling says otherwise.

- **R1. A snapshot holds its `Build`, in place of its layout.** The one
  resolver needs the build, so `gather(snapshot, ...)` could honor no
  mount and read no face below the root from a layout alone. With the
  build in hand, `signal` on a snapshot also names what feeds an input
  port. **Stands as built for the night, and goes first to the user.** It
  departs from point 7's last clause, which rested on a snapshot holding
  no structure, in the direction the ruling wanted. It also needs a
  ruling the coordinator does not make: a `Build` holds its activations
  in a dictionary that grows under a lock, so a published snapshot now
  reaches a value written after publication, against the letter of
  D-023's binding rule (§11.2). The alternatives are a snapshot holding
  the frozen parts the resolver reads in place of the whole build, and
  `gather` on a snapshot limited to what a layout resolves. The successor
  reports which fields of the build the resolver reads for a table
  source, and builds neither.
- **R2. `signal` refuses an unknown name as `:undeclared` under a new
  family `:signal`**, at every kind of path, its candidates the names the
  table holds there. Accepted: `signal` mirrors no selector (ruling 8),
  and the root has no selector family that fits. Appendix C then names a
  third family.
- **R3. `signal` refuses any input face at its path with what feeds it**,
  an assembly's as well as a primitive's. Accepted: one branch fewer, and
  the plain refusal at an assembly would teach less.
- **R4. `state` with a leaf at a component with no store is refused as
  `get_state` refuses it**, and returns `nothing` only with the leaf left
  out. Accepted: it is ruling 7 read literally, and `nothing` for a leaf
  would hide a typo.
- **R5. The label is `Union{Nothing,Symbol}`**, the message without it
  begins "the read is", and a refusal of `state` with a leaf spells the
  selector it evaluates, `get_state("p", :y)`. Accepted. The spelling of
  `state`'s refusal is worth the user's eye.
- **R6. `gather` refuses a bare labeled NamedTuple as `ReadSetMisuse`**,
  as `series` does. Accepted: one shape of read set.
- **R7. A tap set's three lists are `Reads` values already**, so
  `gather(source, tap_set.x)` works with no new code, and ruling 9's "a
  tap set's" holds as the user wrote it. A method on the whole tap set
  would be three lines. Not built: the user's call. The spec draft's usage
  paragraph can name the tap set's lists again.
- **R8. `gather` on a simulation carries no lifecycle gate**, as `signal`
  and `state` carry none today, where `series` asserts a stopped
  simulation. Stands as built, and goes to the user: a read from another
  task while the loop runs sees a table in mid-step, which §10.3 keeps
  from external readers. The gap is older than this increment.
- **R9. The hand evaluation shares the resolver's one loop** and walks
  the typed entry's chain as data. Accepted, an implementation shape.
  Its side fix `_labeled` removes a compile of about 4.7 ms per new label
  set, which the shared loop paid at trim, `series` and attach as well.
  The successor confirms that against `8293a7fb`.

C4, the matched head of `signal`'s address, is confirmed by probe on all
three sources.

**Further rulings of the coordinator.**

- **C10. The library's `signal_ports` becomes `data_ports`.** It names a
  PID's and a tracker's data inputs against their parameter ports, which
  is the sense ruling 5 retires, and an input port is no signal by the
  glossary's entry. `data_ports` sits beside the helper `data_input`
  without differing from it by one letter. The first prototyper left it,
  reading it as the glossary's sense.
- **C12. `get_output` on a root input points to the reads that reach
  it.** At a primitive root the input port is itself a root input, which
  is a signal, so the message "an input holds no signal of its own" was
  false there. It now says the name is a root input of the root component
  and gives `get_input_face(:δe)` and `signal(source, "", :δe)`. The
  reason and the payload are unchanged, and an input fed from elsewhere
  keeps its message. The second prototyper found the contradiction.
- **C11. The sweep also takes `design/rules/code_rules.md` line 199 and
  `design/prototypes/dual_model_uses.jl`**, as the prototyper did. The
  first is a living rule that names a selector, the second a runnable
  script.

**What the docs draft owes the readings**, once the user rules them. It
lands as its own docs commit, after the draft's.

- §14.4 "Reads evaluated by hand" and D-488's bullet say a snapshot
  refuses an input port's name as unknown. Under R1 it names the feeder.
- §11.2 says what a snapshot carries. Under R1 that list and the binding
  rule's reach change.
- Appendix C's `ReadResolution` names two families under `:undeclared`
  and a producer "for an internally wired face or an input port". R2 adds
  `:signal`, and R3 an assembly's input face.
- §14.4 could say that at a primitive root the root inputs are the
  primitive's own input ports, so `get_output("", :δe)` is refused with
  the root input as its feeder.
- D-407 and a new label set's compile: section 13's measurements correct
  what this bullet first said.
- D-487's Rationale names the library's helper and the example's port as
  the names that gave up the word. Under C10 `signal_ports` joins them.

**Handed to the successor**, a second high-tier agent in the same
worktree: C10; stage 3 whole, after the probe
`read_surface_probe_bare_primitive.jl`; the full gate, the examples'
runner and the Documenter build; the mutants not run; the first calls of
`signal` and `state` timed again; the derivative at rest repeated; and
the two reports asked for under R1 and R9.

Also seen and left alone: a `tail -f` from nine days ago on
`Redstone.jl-worktrees/descriptor_fix_notes/mutants.log`, another unit's
file that no longer exists.

## 13. The record

The prototype is the implementation. Two high-tier agents built it on
2026-11-30 in the worktree of section 11, the second from the first's
notes, and the second reported with nothing handed on. This section is
the increment's record by `../../rules/increment_rules.md`. Every figure
is the prototype's, and each probe and log it names sits under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/` with the prefix
`read_surface_probe_`. The prototypers' notes hold each command.

### The shape built

Three patches beside this file, `read_surface_stage1.patch`,
`read_surface_stage2.patch` and `read_surface_stage3.patch`. Each applies
over the one before, the first over the docs draft, and the three rebuild
the prototype's final tree exactly. So the stages land as three commits
or as one, and each stage's tree passed its runners alone. The scratch
holds the prototypers' cumulative patches under the same names.

- **Stage 1, the renames**, 52 files, 862 lines each way. The two selectors and their holder
  types; `port` to `signal` with its relatives, `port_addr` to
  `signal_addr` and the examples' `logged_port` to `logged_signal`; the
  library's `signal(u)` to `data_input(u)` and `signal_ports` to
  `data_ports` (C10); the examples' port `signal` to `truth`; the test
  helpers' argument to `column`. It sweeps `src/`, `test/`, `examples/`,
  `docs/src/`, `README.md`, `design/code_map.md`, five companions,
  `design/rules/code_rules.md` and `design/prototypes/dual_model_uses.jl`.
- **Stage 2, `gather` on a source and the leaf address**, 14 files, 514
  lines added and 136 removed.
  - `src/readers.jl`: `_resolve_reads` is split, and `_resolve_entries`
    is the one loop that runs the mount, the rebase, the source rule and
    the resolution for the compiled reader and the hand evaluation alike.
    The sources are `:executor`, `:table` and the new `:model`, which
    refuses `get_deriv` as `:deriv_at_rest`. The hand evaluation resolves
    each selector to its typed entry, reads the value at its home and
    walks the entry's chain as data. `signal_addr` moves here from
    `src/build.jl` and matches the head of the address. `_labeled` turns a
    label set into a vector before the loop.
  - `src/model.jl`, `src/sim.jl`, `src/dataplane.jl`: `gather` on each
    source, `signal` and `state` with a leaf. A `Snapshot` holds its
    `Build` in place of its layout (R1).
  - `src/diagnostics.jl`: `ReadResolution`'s label is
    `Union{Nothing,Symbol}`, with a message form without it, the family
    `:signal` under `:undeclared`, and the reasons
    `:input_port_not_output` and `:deriv_at_rest`.
  - `docs/src/api.md` takes the usage rule of ruling 9. There is no
    separate user guide under `docs/src`.
- **Stage 3, the tutorial**, 10 files, 102 lines added and 137 removed. Chapters 1 to 3 run
  `Longitudinal()`; chapter 1's section "A name for the plant" becomes one
  paragraph at the head of "The root and the frame"; the conditions are
  one `set`; the `""` reads count 4, 5 and 8, as section 7 predicted.
  `aircraft()` leaves the examples, `level_flight()` and
  `longitudinal_taps()` read at `""`, and the test helper `at_trim` takes
  the state values and returns one `set`. Three companions and
  `../roadmap_tutorial.md` follow. No pin in
  `examples/test/test_longitudinal.jl` moved.

### The runs

- The gate on the final worktree, C12 and the two tests added against
  surviving mutants included: 11 162 of 11 162, in 11 min 14 s
  (`gate_c12.log`). After stage 3 alone it read 11 159 of 11 159.
- The examples' runner: 225 of 225 after each stage and on the final
  worktree.
- The Documenter build: exit 0, its one warning the skipped deployment of
  a local build. The rendered numbers match the pages' prose.

### Measurements

- **The bare primitive against the grouped model**, run before
  `aircraft()` went (`bare_primitive.jl`): chapter 1's `V` and `h` and the
  state, the trim's solution and state, and `A`, `B`, `C` and `D` are
  equal bit for bit. At `V = 20` the two trims give the same solution and
  neither converges.
- **The scope** by word-bounded grep at `8293a7fb` equals section 7's
  table for `src`, `test`, `examples`, `docs/src`, the code map and the
  companions. Calls to `port`: 585 by `\bport\(`, 19 in `src`, 565 in
  `test` and one in the README, 119 of them passing `""`. Section 7's
  "about 538" came from another pattern.
- **First calls**, through the public entry points in a fresh process
  with `--startup-file=no`, on a `Longitudinal()` root (`latency5.jl`):
  `signal(sim)` 38 to 39 ms, then 0.01 ms for another name; `state(sim,
  "")` 68 to 70 ms; `state(sim, "", :V)` 62 to 63 ms, then 0.02 ms for
  another leaf; `signal(snapshot)` 4.7 ms, then 0.007 ms. `gather` of one
  selector 38 ms, of a read set 33.5 ms (`latency.jl`), and a new label
  set 0.02 to 0.04 ms since `_labeled` (`latency4.jl`).
- **`_labeled` and the services** (`labeled.jl`, three runs a tree). A
  new label set costs trim 262 to 270 ms on the worktree and 262 to 275 ms
  at `8293a7fb`, `series` 4.9 to 5.6 ms against 5.8 to 6.9 ms, and attach
  34.5 to 36.3 ms against 36.3 to 37.7 ms. So `_labeled` removes the hand
  evaluation's own 4.7 ms and about a millisecond elsewhere, and the first
  prototyper's guess that it removed 4.7 ms from the services is not
  confirmed. Every service compiles per new label set in both trees, which
  D-407's Rationale words otherwise. That wording is older than this
  increment and is left to the user.
- **The derivative at rest** (`deriv_at_rest.jl`): after `init!` the
  buffer is zero where `x_deriv` gives −0.19543 for `V̇`; after one
  `step!` it reads −0.19678264878 against −0.19678208933; after a second
  `init!` it still holds the first run's −0.40238990370 where `x_deriv`
  gives 1.35168. Point 5 is confirmed.
- **The matched head** (C4): on a model with faces `pose` and `pose.v`,
  `signal(src, "", "pose.v")` reads the longer face and `"pose.v[2]"` its
  component, on all three sources.
- **A primitive root's input** (`root_feeder.jl`): `gather(sim,
  get_output("", :δe))` is refused as `:input_port_not_output`, and
  `signal(sim, "", :δe)`, `get_input_face(:δe)` and `signal(latest(sim),
  "", :δe)` read the value.

### What the tests pin, with the mutant that turns each red

In `test/test_readers.jl`, under `test_gather_by_hand`:

- **The hand walk equals the compiled reader on every source**, on a
  state whole and by index, a discrete `s`, an output, both faces, a
  mounted set and a `.name` and `[k,l]` address. Mutants: the walk drops
  its last step, 18 failures; `signal` on a model or on a snapshot drops
  the chain, 8 and 4.
- **The source rule.** A snapshot refuses a store selector and a model
  refuses `get_deriv`. Mutants: the model's source admits `get_deriv`, 2;
  a model's or a snapshot's lone selector resolved as `:executor`, 1
  each; a model's read set resolved as `:executor`, 1; a snapshot's read
  set resolved as `:executor` survived, and the test added for it reads a
  collected `[(:a, :store_selector)]`.
- **A lone selector throws alone, a read set collects in authored order,
  a bare NamedTuple is `ReadSetMisuse`.** Mutants: the misuse fallback
  returns, on a model and on a snapshot, 1 each.
- **The head of `signal`'s address is the longest name.** Mutant: the
  longer face dropped so the shorter matches, 9.
- **An input's name is refused with what feeds it**, by `get_output` and
  by `signal`. Mutants: the branch of `get_output` dropped, 3; `signal`'s
  dropped, 3.

In `test/test_store.jl`, `test/test_library.jl` and
`test/test_diagnostics.jl`:

- **`state` with a leaf is `get_state` evaluated now**, behind the path
  check. Mutants: the leaf form taking the leafless shortcut, 11; the
  path gate dropped survived, and the test added for it reads the
  `PathResolution`'s entry as `state`.
- **The value reads' refusals are `ReadResolution`** where they were
  `ArgumentError`, `:port_shape` and the family `:signal` among them.
- **The messages.** Mutants: the label kept as a symbol where there is
  none, 3; a root feeder rendered as a port, 1; the arm for
  `:deriv_at_rest` dropped, 1; the feeder dropped from the input-port
  message, 2; the arm for the family `:signal` dropped, 1.

A further mutant drops C12's branch of the message and turns one
rendering assertion red. Twenty-one mutants ran. Nineteen went red at
once, two survived, and both are red since the two added tests. Each mutant was reverted, and the
worktree's source matches the saved patch.

### Readings the second prototyper took

- **Chapter 1 says a primitive may be the whole tree in one paragraph**,
  with the root's path, and names neither `Group` nor chapter 4, by the
  roadmap's page rules. Accepted.
- **`at_trim` takes the state values** and returns one `set`. Accepted, a
  test helper's shape.
- **Chapter 3's page says the framework names "the state, the instant and
  the component, here the root component"**, which is what the printed
  `StepError` says of a primitive root. Accepted.

### For the user's ruling on R1 and R8

- **R1.** On a snapshot the resolver reads the build's structure, its
  outputs and the nominal activation's layout and declarations. All are
  filled before `build` returns and never written again. The one thing
  written later is the activations dictionary, which gains other scalar
  types' entries under its lock, while the nominal entry never changes.
  The alternatives: the resolver taking the three frozen parts in place
  of the build, which changes 19 signatures in `src/readers.jl`, every
  caller and the `Snapshot` struct; a second `Build` value per model with
  the nominal activation alone, frozen by convention only; or a snapshot
  limited to what a layout resolves, which is two resolvers again. The
  coordinator recommends the shape as built, with §11.2 saying that a
  snapshot shares its build and that the binding rule covers what a
  reader reaches through it.
- **R8.** A read through a simulation from another task while the loop
  runs sees a stage's value or a torn cell, never a crash. `latest(sim)`
  is the read that keeps §10.3. Gating the four reads costs three or four
  forwarder hunks in `src/sim.jl`, a sentence in three docstrings,
  Appendix B's bullets and one testset of about ten assertions. The
  second prototyper put `assert_stopped` on the four forwarders in a
  scratch copy, `read_surface_probe_r8_gated`, and ran the gate there:
  11 162 of 11 162, with a probe showing the three reads refused as
  `ServiceLifecycle` during a run and admitted after it. No test reads
  through a simulation in mid-run, and a read at `:errored` still passes.
  The coordinator recommends the gate, in this increment: it costs no
  test, `series` already carries it, and `gather` is a new door that
  would otherwise open ungated.

### Bookkeeping

- `design/code_map.md`: the entries of `build.jl`, `dataplane.jl`,
  `diagnostics.jl`, `model.jl`, `readers.jl`, `sim.jl` and `library.jl`.
- The companions `linearization_walkthrough.md`,
  `trim_environment_walkthrough.md`, `dual_model_uses.md`,
  `pid_anti_windup.md`, `lqr_tracker.md`, `longitudinal_aircraft.md`,
  `time_quantities.md` and `examples_inventory.md`.
- `../roadmap_tutorial.md`: the arc's opening line and page rule 6.
- `../../pending.md`: this increment's bullet, retired at the close. It
  names the renames themselves and was not swept.
- The docs draft and the amendments section 12 lists, as two docs commits
  ahead of the code.

### Out of scope

- The inspector's side, which waits for its pin bump (section 6).
- An empty address reading a whole named store or contract (point 1).
- A `gather` method on a whole tap set (R7), the user's call.
- The first-use sweep of "signal" and a glossary entry for "value read"
  (section 11).
- D-407's wording on a new label set's compile.

### The cold review

Launched on 2026-11-30 while the user was away, on the scratch copy
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/read_surface_review`, with
its notes and probes beside it under the prefix `read_surface_review_`.
One independent high-tier agent, with an open mind, probe scripts outside
the tree, and "empty is acceptable". It reviews the final stage 3 patch
on its own scratch copy of `8293a7fb`, since the docs draft waits for the
user and nothing has landed. It runs the gate on the Julia floor
`Project.toml` declares, the examples' runner and the Documenter build.
It probes what the tests above do not: the hand walk against the compiled
reader on address shapes the testset omits; every refusal's message read
as a user would; the three sources' docstrings against what the calls do;
the renames' sweep for a missed or a wrong hit, the word "port" kept
wherever it means the declared thing; the tutorial's three pages read
cold against the roadmap's page rules; and the spec and log draft against
the code. It gives its own view on R1 and R8. It reverts each fix alone to
show a test goes red, and a surviving mutant is a missing test or an
acceptable survivor named with its reason.

## 14. The cold review's record

The reviewer reported on 2026-11-30, having reviewed the final patch on
its own copy. Its notes, probes and mutant logs are in the scratch under
the prefix `read_surface_review_`. The user was away, so the coordinator
ruled each finding. None is ratified.

**Its runs**, on Julia 1.13.3: the gate 11 162 of 11 162, the examples'
runner 225 of 225, the Documenter build exit 0, the rendered numbers of
the three chapters read against their prose.

**What it verified by running code.**

- The hand walk equals the compiled reader on a model, a simulation and a
  snapshot for nested `.name` chains, `[k,l]` and a linear index on matrix
  leaves, a bare store and a bare contract with headless addresses, a
  discrete `s`, a mount chain two levels deep, a face carried through
  three export levels, opaque leaves and a set of 40 labels. `gather` on
  each logged snapshot equals the row `series` gives.
- Sixteen calls of `gather`, `signal` and `state`, refusals included,
  leave the model unmoved: buffers, stores, cells, clock, cursor, status,
  the fresh-table flag and the build's activations.
- C4 holds on primitives, assemblies and the root on all three sources,
  with face names such as `w[1]`, `w]` and `w x` read whole.
- The sweep left no stale name, and "port" for the declared thing,
  `port_views` and `PortView` are intact. Chapter 1 reads cold and never
  names `Group`.

**Findings, each with the coordinator's ruling.** A fixer, the second
prototyper resumed, applies those marked to fix, as one patch after
stage 3.

1. **The battery is red on the patch.** Stage 1's sweep renamed inside a
   generated link definition of
   `../../companions/linearization_walkthrough.md`, and `check_refs.jl`
   reports one dangling anchor. To fix, by `linkify.jl`. At landing the
   battery runs before each stage's commit, so stage 1's commit takes the
   corrected line.
2. **`get_deriv` on a model is refused before it is resolved**, so a
   discrete component's derivative and an undeclared field both read
   `:deriv_at_rest`, whose message sends the user to trim, which refuses
   them otherwise. To fix: resolve first, and raise `:deriv_at_rest` for
   an entry that resolved.
3. **A port name with a dot splits `signal` from `get_output`.** `signal`
   matches its head (C4) and `get_output` parses its own, as D-418 keeps
   it for the path selectors, a field name being an identifier. With ports
   `a` and `a.b` on one primitive the two read different cells. Not fixed:
   it is a design call, to extend D-418's match to `get_output` or to
   state the split in §14.4, and it needs a port name no identifier
   spells. For the user.
4. **Three messages**: a headless `signal` at a primitive with no outputs
   says its ports "are named, none"; a headless `signal` at a primitive
   root lists a root input among "output ports"; and the general
   `:input_port_not_output` message names no call. To fix.
5. **`gather` on a whole tap set advises `reads(…)`**, where the fix is
   one of its lists. To fix in the refusal's wording, with
   `docs/src/api.md` saying "a tap set's lists". The method on a whole tap
   set stays the user's call (R7).
6. **Two locals shadow Base functions `src` calls**, `values` and `names`,
   and `_evaluate_one` and `_evaluate_set` sit beside the API verb
   `evaluate!`. To fix, by `../../rules/code_rules.md`.
7. **Text R1 left stale**: two comments and three docstrings that still
   describe a snapshot holding a layout, or lock-free reads. To fix, to
   say what the code does.
8. **Cosmetic**: the README's comment column and a colon in `api.md`. To
   fix.

**Its mutants.** A control that drops the walk's last step went red with
18 failures, the record's own count, and three mutants were confirmed in
their files during their runs. Eleven mutants of its own all survived:

- ten want a test each, on a headless `state` and `signal` at a bare
  store, a headless address with bad syntax, the `field` of two refusals'
  payloads, a mounted read's feeder, a lone selector's `PathResolution`
  message, `get_deriv` on a snapshot, the leaf a simulation's `state`
  forwards, and a bare store's stepped read by hand. To fix, each test
  checked against its mutant.
- one is an equivalent: C12's arm tests a producer that the empty path
  already implies. To fix by dropping the dead condition, once a probe
  confirms no other producer reaches the arm.

Three of the eleven route to the full suite and ran on subsets only.

**Where the docs draft and the code disagree**, beyond section 12's list.

- §14.4 said a value read refuses "a name left out where the component
  has several". A primitive with one named output is refused too, as
  Appendix B says. This was the draft's error and depends on no reading,
  so the coordinator corrected the sentence in the real tree's draft and
  regenerated `read_surface_docs_draft.patch`. The scratch commit
  `8293a7fb` keeps the old sentence, which no code reads.
- §14.4 says "the table of a `Model` at a settled boundary", and nothing
  enforces it: a model at `:built` reads zeros. Left for the user, beside
  R8.
- §11.2 says reading is lock-free and that nothing reachable from a
  snapshot is written again. Under R1 both are false to the letter.

**Its view on R1 and R8**, which agrees with the coordinator's.

- R1: keep it as built and amend §11.2. On one task it made 20 000
  snapshot reads while another made six new activations, all correct. A
  hand read on a snapshot takes the build's lock briefly, the loop never
  takes it, and publication stays wait-free. To keep `signal(snapshot)`
  lock-free, the snapshot could also carry its activation.
- R8: add the gate in this increment. It made 4 148 reads from another
  task during `run!` with no error and no warning, so a torn read is
  silent today. The gate leaves a `:built` model reading zeros, and reads
  through `sim.model` stay ungated.

## 15. The fixes to the review's findings

The second prototyper, resumed as the fixer, applied section 14's rulings
in the prototype's worktree on 2026-11-30. The fixes are a fourth patch
beside this file, `read_surface_stage4.patch`, 13 files, 153 lines added
and 54 removed, which applies over stage 3. The four patches rebuild the
fixed tree exactly. It lands as the commit that fixes the review's
findings.

**The runs on the fixed tree**: the gate 11 185 of 11 185 in 10 min 42 s,
the examples' runner 225 of 225, the Documenter build exit 0.

**By finding.**

- **1.** `linkify.jl` restored the anchor in the companion and touched
  neither the spec nor the log. The battery is green in the worktree.
- **2.** `_resolve_entries` raises `:deriv_at_rest` only after the read
  resolved. A test gathers two derivatives on a model and reads
  `:discrete_deriv` and `:undeclared`. The mutant that puts the check back
  first turns it red.
- **4.** A headless `signal` at a primitive refuses under the family
  `:signal`, with its own wording and one for an empty list, so two pins
  moved from `:output_port` to `:signal`. The general
  `:input_port_not_output` message ends with the read that reaches the
  value, `get_output` or `signal` for a producer's port and
  `get_input_face` for a root input. Five rendering assertions, three
  mutants, all red.
- **5.** `gather` on a `Taps` is `ReadSetMisuse` with a new reason,
  `:tap_set`, whose message names the lists `x`, `u` and `y`. No method on
  `Taps` was added. **Appendix C does not list `:tap_set` yet**, which
  joins what the docs draft owes the readings (section 12).
- **6.** The locals are `read_values` and `signal_names`. The helpers
  `_evaluate`, `_evaluate_one` and `_evaluate_set` are `gather_labeled`,
  `gather_selector` and `gather_read_set`, each with the verb of the call
  it serves and a target, as the rule on a prefixed twin asks.
- **7 and 8.** The two comments, the three docstrings, the README's
  column and `api.md`'s colon.
- **The dead condition** in C12's arm is dropped. A probe shows that only
  the producer `("", name)` reaches the empty path, on all three sources
  of a primitive root.
- **The ten missing tests** are in `test/test_readers.jl`. Each of the
  reviewer's mutants A to H, M and U now fails between one and six
  assertions on the readers, store and diagnostics runners. The test for
  a bare store's stepped read sits beside `hand_reads()` and not in it,
  whose model has no bare store.

Finding 3 is not fixed, as ruled. The reviewer checks the delta next, on
its own copy.

## 16. The delta check, and the state at the end of the night

**The delta check.** The reviewer, resumed, applied the fix patch over
stage 3 on its own copy on 2026-11-30. Its verdict: each fix does what
its finding asked, every message it read again is true and names its
fix, and the delta brings no new fault.

- The battery is green on the fixed tree, `linkify.jl` a no-op.
- Its probes for findings 2, 4 and 5 pass on the fixed tree.
- Its mutants A to H, M and U, re-anchored and applied alone on the
  readers, store and diagnostics runners, all go red, with 1, 6, 3, 1, 1,
  1, 1, 1, 2 and 3 failures. None survives.
- It did not rerun the gate, the examples or the docs build, which the
  fixer ran on the same tree (section 15).

It adds three points, none fixed:

- Appendix C owes two more lines: the side `:signal` under `:port_shape`,
  beside the family under `:undeclared`, and the reason `:tap_set` of
  `ReadSetMisuse`.
- `series` on a whole tap set still advises `reads(…)`. The new wording
  lives in `gather`'s refusal, which `series` does not use. One method
  would cover it. It is outside this increment's ruled scope.
- A feeder named under a mount is spelled by its root path. For
  `at("w", reads(a = get_output("trig", :sig)))` the refusal suggests
  `get_output("w/plant", :y)`, right as a lone read and wrong pasted back
  inside the mount. The payload carries the mount beside it.

**The state.**

- Master is at the commit that adds this section. `origin/master` is at
  `b6bf28ba`, so the night's commits are local, all of them to this
  folder and to `../../pending.md`. Nothing is pushed.
- No code has landed. The docs draft is uncommitted in the real tree,
  in `design/spec.md` and `design/log.md`, battery green, and waits for
  the user's review (section 11). It carries one correction since it was
  first shown (section 14).
- The increment is built, reviewed, fixed and delta-checked in scratch.
  It is four patches beside this file, which apply in order over the docs
  draft: stage 1 the renames, stage 2 `gather` on a source and the leaf
  address, stage 3 the tutorial, stage 4 the review's fixes. On the fixed
  tree the gate reads 11 185 of 11 185, the examples 225 of 225, and the
  Documenter build exits 0.
- No agent is running. The two prototypers and the reviewer answered the
  session `redstone-jl-8c` alone, at about 405k, 400k and 370k tokens, so
  a successor resumes none of them.

**What waits for the user**, in the order it blocks the landing.

1. **The docs draft**, to review and commit.
2. **R1**, a snapshot holding its `Build` (sections 12, 13 and 14). The
   coordinator and the reviewer both recommend it as built, with §11.2
   amended.
3. **R8**, the lifecycle gate on the reads through a simulation. Both
   recommend the gate in this increment. It is not in the patches. The
   scratch copy `read_surface_probe_r8_gated` holds it and passed the
   gate; landing it needs a fixer, a testset and a docstring sentence.
4. **Finding 3**, a dotted port name under `get_output` (section 14).
5. **R7**, a `gather` method on a whole tap set, and with it `series` on
   one.
6. **The coordinator's rulings**, to ratify or reverse: C1 to C12, the
   readings R2 to R6 and R9, and the review's findings as ruled.
7. **The spec's loose ends**: the first-use sweep of "signal", a glossary
   entry for "value read" (section 11), a model at `:built` reading zeros
   (section 14), and D-407's wording on a new label set's compile
   (section 13).
8. **Three commits and a fix commit, or one commit**, for the code.

**The landing, once the user has ruled.**

1. Commit the docs draft from the real tree, battery first.
2. Write and commit the readings' amendments as a second docs commit:
   the lists in sections 12, 14, 15 and this one.
3. Apply the four patches in order with `git apply`. Before each commit
   run `linkify.jl` and the battery, since stage 1's sweep renames inside
   one generated link definition that `linkify.jl` restores (section 14,
   finding 1), then the routed runners. A ruling that changes the code
   goes to a fresh fixer first, and a fresh reviewer checks its delta.
4. The gate on the real tree, then the user's diff of the arc and the
   push.
5. Retire the `../../pending.md` bullet, and clear the scratch.

**The scratch**, all under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/`, to clear after the
push and not before:

- two git worktrees, `read_surface`, the prototype's, at the stage 4
  state, and `read_surface_review`, the reviewer's, at the same state,
  both detached at `8293a7fb`;
- the cumulative patches `read_surface_stage1.patch` to
  `read_surface_stage4.patch`, and `read_surface_docs_draft.patch`;
- the prototypers' notes `read_surface_prototype_notes.md` and their
  probes, logs and copies under `read_surface_probe_`, the gated copy
  `read_surface_probe_r8_gated` among them;
- the reviewer's notes `read_surface_review_notes.md` and its probes,
  logs and copies under `read_surface_review_`.

The coordinator's context watch is
`/private/tmp/claude-501/-Users-miguel--julia-dev-Redstone-jl/de7ca27e-734d-42b8-9ff4-e4444c57ee6a/scratchpad/context_watch.py`,
a session file a reboot clears.

## 17. The user's rulings at the wrap-up, 2026-11-30

A second session, `redstone-jl-35`, took the wrap-up with the user on
2026-11-30. Each ruling below is the user's, with the reason given at the
time. They close section 16's list of what waits, the commit shape
excepted, and they change what lands.

1. **The docs commit is the coordinator's to judge.** Every reading is
   now ruled, so the draft and its amendments land as one docs commit and
   not as two.
2. **R1 stands as built.** A snapshot holds its `Build`, and §11.2 says
   that a snapshot shares its build and what the binding rule covers
   through it. The reason is ruling 6's one resolver, which needs the
   structure to honor a mount and to follow an input face to its root
   input. A side effect is that `signal` on a snapshot names what feeds an
   input, as a simulation and a model do, where point 7 left the snapshot
   the plain refusal.
3. **R8: the lifecycle gate lands in this increment**, on a simulation's
   `signal`, `state`, `gather` and `modes`, as `ServiceLifecycle`. The
   refusal of `signal` and of `gather` points to `latest(sim)`, the read
   that serves a running simulation. `state` and `modes` have no form on a
   snapshot, so theirs does not.
4. **The value reads take no leaf address.** This reverses ruling 7 and
   the reading of section 3 on the walk of a value read's steps.
   `signal(source, path, name)` looks its name up exactly, a `Symbol`, or
   left out at a bare port, as `port` did before the increment.
   `state(source, path)` returns the whole state. The user set aside that
   the leaf address was built and asked whether it would be built again
   for coherence and simplicity. The reasons:
   - A selector needs an address because it describes a read that has no
     value yet. A value read returns a value, and Julia's own access walks
     it: `state(sim, "plant").V`, `signal(sim, "plant", :pose).q[2]`.
   - With `gather` in the same increment, the leaf form of `state` was a
     third spelling of one read, and its body was the one line
     `gather(model, get_state(path, leaf))`.
   - It brought the address grammar's edge cases where nothing needs
     them: the matched head (C4), the split with `get_output` on a dotted
     name (finding 3), R4, and the spelling of `state`'s refusal in R5.
   - Nobody used it. The tutorial, the README and the examples never call
     a leaf form. The tests written for it do, about 10 calls of `state`
     with a leaf and 12 of `signal` with steps.

   The rule that results: a value read returns what one home holds, a
   selector takes an address, and `gather` evaluates a selector now. The
   name stays on `signal` because it is part of the table's key. The
   table holds one cell per path and name, and a component has one state.
   An assembly's and the root's names are faces, which may hold a dot, so
   no field access spells them. Rejected: a name without steps on `state`,
   for the parallel with `signal`. It is sugar for `.V`, and it invites
   the steps back.

   What falls with the ruling: C4, R4, R5's spelling of `state`'s refusal,
   and finding 3 as a matter of this increment. `get_output` parses its
   head and the face selectors match theirs, which is D-418's own
   difference and older. What stays: R2's family `:signal`, R3's feeder
   for any input's name, on all three sources, point 6's `ReadResolution`
   with its optional label, and the name left out at a bare port.

   The user asked who calls `state`, and whether `modes` should join the
   value reads. `state` has about 330 calls in `test/`, three in the
   examples' tests, and one each in the README and the tutorial. No
   service and no library code calls it. `modes(source, path)` exists
   already, on a model and a simulation, with about 200 calls in `test/`.
   So the value reads are `signal`, `state` and `modes`, and they cover a
   component's stored data. Only `signal` reads a snapshot, which holds no
   store.
5. **`gather` takes a whole tap set** (R7), and returns
   `(x = …, u = …, y = …)`, each list's labeled values. On a snapshot it
   is refused, since a tap set's `x` list holds store selectors. `series`
   gains no method, for the same reason. Its refusal of a tap set names
   the lists, which is the `ReadSetMisuse` reason `:tap_set` that stage 4
   gave `gather`.
6. **The coordinator's rulings are ratified**: C1 to C12, R2, R3, R5, R6
   and R9, and the review's findings as section 14 ruled them. Ruling 4
   above leaves C4 and R4 with nothing to rule.
7. **The spec's loose ends.**
   - The first-use rule applies to "signal" in every section. The sweep is
     done and sits uncommitted in the real tree with the draft (below).
   - "Value read" takes a glossary entry.
   - D-407 takes an annotation, written and uncommitted. Section 13 said
     that D-407's Rationale words the compile cost otherwise. That
     overstated it: the Rationale already says a new label set costs a few
     milliseconds, and the measurement confirms it for `series`. The
     annotation qualifies the Position's "never on the label set", which
     holds for the compiled bodies alone.
   - **A model at `:built` is not refused.** §14.4 and the docstrings say
     what a read returns at each status: zeros before the first `init!`, a
     settled boundary at `:consistent`, and what a throw left otherwise.
     The coordinator first recommended a refusal at `:built` and withdrew
     it. A throw inside `init!` writes `:built`, the status of a fresh
     model, and the simulation's lifecycle derives from it, so a refusal
     closes every read after a failed `init!`. Those reads explain the
     throw: the state the plan applied and the cells the sweep wrote
     before it. A `StepError` carries the component, the function, the
     time and the cause, and no value. Boundary zero is where a new model
     fails first. Telling a fresh model from a failed door needs a new
     status, which reopens D-441. The hazard guarded is narrow, since
     `run!` and `step!` already refuse a simulation at `:built`.
8. **§5.2's sentence on produced signals is reworded**, in the spec and
   not in the log. The glossary's new entry counts a root input as a
   signal, and the root input's entry says no component produces it. The
   bold ruling under D-035 becomes "The signal table holds each signal
   once, where it originates, and never a transported copy". Appendix A's
   "One home per datum" and the glossary's entry of that name follow, and
   the signal table's entry and its repeated gloss lose the word
   "produced".
9. **The commit shape waits** until the work above is done.
10. **A mode selector joins the family**, `get_mode(path, leaf)`, with the
    holder `GetMode`. The user reopened the reading of section 3 that
    `modes` gains no selector, and reversed it. The family is six, where
    ruling 3 of section 2 kept it at five against folding `get_face`. The
    reasons:
    - The write side reaches three stores and the read side two. A
      condition sets a mode, as in `set(m = (count = 1,))`, and no
      selector reads it back.
    - A selector should not need the author's help. `get_state` exists so
      that a state is read without an output port. Section 3 sent a mode
      to an output port, which the user of a library component cannot add.
    - It completes the pairing of the value reads with the selectors:
      `state` with `get_state`, `signal` with `get_output` and the face
      selectors, `modes` with `get_mode`.
    - A compiled reader of a stopped-sim service may need a continuous
      primitive's mode, such as a trim check that the trimmed point sits
      in the expected mode. This is the user's case.
    - It is cheap. `get_state` already resolves a discrete component's `s`
      to an entry that reads its store, and the mode selector is the same
      over the `m` declarations and stores.

    What it is: a path selector and a store selector. It resolves on a
    model or a simulation through `gather`, and in a trim problem's read
    set. A snapshot refuses it as `:store_selector`, as it refuses
    `get_state`, so `series` and a binding cannot use it, and a mode's
    history still takes an output port. The refusal says so. A tap set
    refuses it, a mode having no derivative. Its address reads as
    `get_state`'s reads a discrete store: a mode's name heads it, a bare
    `m` store takes a headless one, and an unknown name is `:undeclared`
    under the family `:mode_field`.

    The name is singular, as the other selectors' are: it reads one mode,
    as `get_state` reads one state field. `get_modes` would mirror the
    value read `modes`, which returns them all. The coordinator proposed
    the name and that the selector land in this increment, as a sixth
    patch, and the user accepted the proposal. One review then covers the
    fifth and sixth patches, where a separate increment would pay the
    pipeline again and would supersede D-488's rejection of the selector a
    day after it landed.

One point of section 16 has no ruling and stays as built: a feeder named
under a mount is spelled by its root path.

**The sweep of "signal".** A high-tier agent applied the first-use rule in
`design/spec.md` and committed nothing. It read a section as a numbered
`###`, a chapter's opening text, or a whole appendix. Twenty-two sections
took the gloss and the link, Appendix B took the gloss on the draft's
link, and four glossary entries took a link. Ten sections that use the
word carry no link, because every use there sits inside another term's
gloss or in a compound such as "signal flow" or "signal path". Two
sentences now carry two glosses, in §4.4 and §5.5, which the first-use
rule forces. The battery is green, and the spec differs from the saved
draft by the sweep alone, 102 lines.

**Master moved.** A peer session committed `52d86731`, four lines of
`test/test_diagnostics.jl`. The four patches still apply in order on that
tip, checked in a throwaway worktree.

**What changes in the landing**, against section 16's order.

1. A fresh high-tier fixer applies rulings 3, 4 and 5 and ruling 7's
   docstrings in the prototype's worktree, as a fifth patch over stage 4,
   and runs the gate, the examples' runner and the Documenter build. A
   second fresh fixer then builds ruling 10's selector as a sixth patch,
   to the spec's text.
2. The docs land as one commit: the draft, revised to rulings 2 to 8 and
   10, with the amendments sections 12, 14, 15 and 16 list.
3. A fresh reviewer checks the fifth and sixth patches and the docs
   against the code.
4. The patches then apply as section 16 says, in the shape the user rules.

## 18. The fifth patch, and the docs commit

**The fixer's record.** A fresh high-tier agent built section 17's
rulings 3, 4 and 5 in the prototype's worktree on 2026-11-30. Its delta
is `read_surface_stage5.patch` beside this file, 934 lines, which applies
over stage 4. The five patches rebuild its tree exactly, checked on two
exports of `8293a7fb`. Its notes, probes and logs are in the scratch
under the prefix `read_surface_fixer_`.

- **The value reads** (ruling 4). `signal_addr(build, layout, path, name)`
  looks a `Symbol` up exactly among the names the layout holds at the
  path. A name left out reads a bare output, or is refused as
  `:port_shape`. An input's name is refused with its feeder, and any
  other as `:undeclared` under the family `:signal`. The head match, the
  parse and the chain walk are gone from `signal`. `state` has no method
  with a leaf. `signal_addr` stays in `src/readers.jl`.
- **The gate** (ruling 3). The four forwarders in `src/sim.jl` call
  `assert_stopped`. The `ServiceLifecycle` message at `running` gains a
  clause for `signal` and `gather`, "read the published snapshot instead",
  with the call on `latest(sim)`.
- **The tap set** (ruling 5). `gather` on a model and on a snapshot takes
  a `Taps` in `src/linearize.jl`, where the type is defined. `series`
  routes a tap set to the reason `:tap_set`, whose message names `series`
  and the `u` and `y` lists.
- **The runs** on its final tree: the gate 11 198 of 11 198, the examples'
  runner 225 of 225, the Documenter build exit 0, the battery green.
- **The mutants**: twenty, all red, each reverted. They cover the exact
  lookup, the two removed methods, the gate on each of the four reads and
  its admission at `:built` and `:errored`, the pointer's two ops, the
  tap set's order, values and snapshot refusal, the `series` reason, the
  three reworded messages, and the feeder.

**Its readings, each accepted by the coordinator.**

- A tap set's lists are gathered in turn, `x`, `u`, `y`, and the first
  list with a refusal throws its own. Collecting all three into one throw
  would need its own dedup of a failed shared mount.
- A snapshot refuses a tap set only through its `x` list's store
  selectors, so a tap set with an empty `x` reads on a snapshot. Section
  17's ruling 5 said a snapshot refuses a tap set, and the docs now say
  what is built.
- A name left out is refused under `:assembly_face` at an assembly and
  under `:signal` at a primitive, as stage 4 had it.
- The pointer to `latest(sim)` is a clause on the shared message and no
  message of its own.

**Ruling 7's fact was wrong, and the user ruled the correction.** The
fixer stopped on the docstrings of ruling 7. A fresh model does not read
zeros (`read_surface_fixer_probe_status.jl`). Its stores hold their
declared initial values, and its table holds what the build's probe left,
which §9.3 calls garbage once the build finishes (D-051). The reviewer's
"zeros" was true of its own fixture alone. The probe confirms the other
half: after a failed `init!` the status is `:built`, the state is the one
the plan applied, and the cells hold what the sweep wrote. The
coordinator put the correction to the user, who kept the ruling: no read
is refused for a model's status, and the text says what a read returns
before the first `init!`. The docstrings are owed, and go to the second
fixer with this wording: "The value follows the model's status. Before
the first `init!` the stores hold their declared initial values and the
table what the build's probe evaluation left. At `:consistent` it holds a
settled boundary. After a throw it holds what the throw left, so the read
explains a failed `init!` or a failed frame."

**Seen by the fixer and left alone.** `_compile_reads`'s fallback in
`src/readers.jl` builds the `:not_a_read_set` refusal itself, beside
`_not_a_read_set`. `signal` at an assembly with the name left out renders
the selectors' message, which speaks of an address.

**The docs.** A high-tier agent revised the draft to section 17 in the
real tree, in two rounds, and the coordinator read its diff. The draft
and every amendment landed as one docs commit, `032592cd`, battery green,
with these beyond the first draft: D-488 rewritten, D-489 for the snapshot's build, D-490 for
`get_mode`, annotations under D-023, D-095, D-098, D-124 and D-317, the
gate and the model's status in §14.4, §5.2's sentence, the entry for
"value read", the first-use sweep of "signal", and D-407's annotation.
The reviser lists what a prototype must confirm for `get_mode`: the
refusal's kind in a tap set, the behavior at a component with no modes,
on an assembly's path and under a bare `m` store, the message that points
to an output port, and trim's validation against `m_init`.

**The peers on the real tree.** Three sessions share it, and each commits
by pathspec, `git commit -m "…" -- <paths>`, since they share one index.

- `code-rules` rewrote `design/rules/code_rules.md` and landed it as
  `40cd2d09`. The trap that names `get_input` is kept word for word under
  "Authoring caveats", "Tests", so stage 1's hunk there no longer applies
  and is redone at the landing. A second commit of its own follows, a
  source fix in `src/store.jl`, `src/executor.jl`, `src/trim.jl` and
  `src/linearize.jl` with testsets. It sends the hash when the tree is
  free. Neither session applies a patch or edits while the other's gate
  runs on the real tree.
- The inspector's session edited `design/pending.md` and
  `design/increments/roadmap_tutorial.md`, outside this increment's
  bullet, and committed them as `71995cc5`. Stage 3's two hunks in the
  roadmap sit elsewhere in the file.

**Next.** The second fixer works in a new worktree at master's tip, with
the five patches refitted on it, and builds `get_mode` and ruling 7's
docstrings as a sixth patch. A fresh reviewer then takes the fifth and
sixth patches and the docs against the code.

## 19. The move onto the tip, and the sixth patch

**The patches to land are the six `read_surface_tip_stage*.patch` beside
this file.** They replace `read_surface_stage1.patch` to
`read_surface_stage5.patch`, which were cut against the scratch commit
`8293a7fb` and are removed from the folder. Each tip patch applies over
the one before with plain `git apply`, the first on master.

A second fresh high-tier fixer built them on 2026-11-30 in a new scratch
worktree, `read_surface_tip`, detached at `77d18b82`. Its notes, probes
and logs are in the scratch under the prefix `read_surface_fixer2_`.

**The move.** The five patches applied on `77d18b82` by offset alone,
with no refit, the hunk in `design/rules/code_rules.md` among them.
Outside the files master changed, the moved tree equals the old
worktree's file for file. The routed runners read 2 865 of 2 865 on it.
Master then moved to `eadfa9ed`, the second commit of `code-rules`. The
six patches apply on that tip in order with no refit, checked by the
fixer and by the coordinator in throwaway worktrees. No test has run on
that base, which is the reviewer's to do.

**The sixth patch**, 895 lines.

- **`get_mode(path, leaf = "")`, holder `GetMode`**, in `src/readers.jl`.
  One mechanism serves both stores: `StoreRead` takes the store's letter
  as a parameter, `:s` or `:m`, as `StoreWrite` does in the conditions,
  and `_store_leaf` holds the head lookup that `get_state` and `get_mode`
  share. The `:store_selector` refusal carries the family, and the mode's
  message says a mode reaches the log only through an output port.
- **Ruling 7's docstrings**, in the wording section 18 gives, on `signal`,
  `state`, `modes` and `gather`, with the links to the glossary's entry
  for the value read.
- **The runs** on its final tree: the gate 11 238 of 11 238, the examples'
  runner 225 of 225, the Documenter build exit 0, the battery green. The
  six patches rebuild the tree exactly.
- **The mutants**: fifteen, all red, each reverted. They cover the store
  each read takes, the family under each refusal, the message arms, the
  tap kind, the declaration the modes are read from, and the chain.

**The spec's statements, confirmed by the prototype.** `get_mode` resolves
on a model and a simulation through `gather`, mounted or not, and in a
trim problem's read set against `m_init`. A snapshot's `gather`, `series`
and a binding refuse it as `:store_selector`. A mode's name heads the
address, a bare `m` takes a headless one, and an unknown name is
`:undeclared` under `:mode_field` with the declared modes as candidates.
A component with no modes refuses a headless address as `:store_shape`
with no fields. An assembly's path is `:assembly_path`. The full leaf
address reads at `Float64` and under a `Dual`. The hand evaluation equals
the compiled reader, and the compiled read allocates nothing.

**Its readings, each accepted by the coordinator.**

- A named head at a component with no modes is `:undeclared` with no
  candidates, as `get_state` gives at a stateless component.
- `linearize` refuses the selector in a tap list as `TapResolution` with
  reason `:tap_kind`. `gather` on a tap set checks no list's membership,
  for any selector, so it reads a mode placed in one. D-490 said "a tap
  set refuses it", and now says which call does.
- Only a continuous component declares modes, so the spec's "on either
  tier" had no discrete case, and the sentence is corrected.
- The `:store_selector` refusal carries its family for every store
  selector, `get_state` and `get_deriv` included.
- `m_init` is read bare in the resolver, as the conditions read it.

The docs took these as a second docs commit, `d1f23a64`, battery green.

**Seen by the fixer and left alone.** `_resolve_selector` for `get_deriv`
keeps its own copy of the head lookup that `_store_leaf` now holds, about
six lines. `get_state`'s docstring has no link to `state`. `get_state`'s
`:store_shape` message at a stateless component reads "its state field
names are none", where the mode's says "declares no modes". The code
map's entry for `src/diagnostics.jl` lacks D-488.
`design/companions/linearization_walkthrough.md` calls the family closed
and describes four of its selectors.

**Next.** A fresh reviewer takes the fifth and sixth patches and the two
docs commits against the code, on a scratch copy of `eadfa9ed` with the
six patches applied. Then the commit shape, with the user, and the
landing.

## 20. The second cold review, and the coordinator's rulings on it

A fresh high-tier reviewer took the six patches on master's tip on
2026-11-30, in its own worktree `read_surface_review2`, detached at
`3a64923c`. Its notes, probes and mutant logs are in the scratch under
the prefix `read_surface_review2_`.

**Its runs**, on Julia 1.13.3, the floor: the gate 11 247 of 11 247, the
examples' runner 225 of 225, the Documenter build exit 0. This is the
first run of all six patches on the tip that holds both commits of
`code-rules`.

**Its verdict.** No behavior of the fifth and sixth patches is wrong. It
found two surviving mutants, one promise no test pins, and small
inaccuracies in docstrings, messages and comments. The spec and the log
hold nothing false.

**What it verified by running code.** The gate refuses all four reads on
a paced run, an unpaced run and a `step!`, from a spawned task too, and
admits them at a fresh `:built`, after a failed `init!`, at `:stopped`
and at `:errored`. The hand evaluation equals the compiled reader, by
value and by type, at `Float64` and under a `Dual`, on bare, nested and
matrix modes, a discrete `s`, dotted faces, mounts and a set of 40
labels. `get_mode` behaves on every reader as §14.4 says. D-489 holds:
nothing a snapshot's read reaches is written after `build`, every read of
the activations holds the lock, and no loop path takes it. No renamed or
removed name is left in the code, the docs or the companions. No pin of
patches 1 to 4 was removed without a ruling.

**Findings, each with the coordinator's ruling.** A fixer applies those
marked to fix, as a seventh patch.

1. **`get_state`'s and `get_deriv`'s family under `:store_selector` has
   no pin.** A mutant that gives them `:mode_field` survives, so their
   refusal on a snapshot could print the mode's remedy. To fix, by a test.
2. **`signal`'s and `modes`' path refusal is not pinned to the call's
   name.** A mutant survives. To fix, by a test.
3. **`get_mode`'s docstring says a tap set takes it in no list**, where
   only `linearize` refuses it. To fix.
4. **`signal`'s docstrings say an input's name is refused with its
   feeder**, which is false at the root, where a root input reads. To
   fix, with "below the root".
5. **The snapshot's `gather` has no signature line for a tap set.** To fix.
6. **`signal` with the name left out at an assembly speaks of an
   address.** To fix, with its own wording.
7. **An input fed by a root input names only `get_input_face`**, where
   the other arms name the `signal` call too. To fix.
8. **The `ServiceLifecycle` refusal of a read gives the roster's reason.**
   To fix: a read's refusal keeps the clause on the loop owning the stores.
9. **`:not_a_read_set` at `gather` suggests `get_deriv`**, the one
   selector `gather` refuses on every source. To fix, with `get_output`.
10. **The snapshot's build is cited as D-488** in two comments, a design
    line and the code map. To fix, to D-489.
11. **`get_deriv`'s resolver keeps its own copy of the head lookup** that
    `_store_leaf` holds. To fix, by the rule of one mechanism.
12. **A removed form meets a bare `MethodError`**, such as
    `signal(sim, "plant", "y")`, where the selectors take a string or a
    `Symbol`. For the user: whether `signal` takes a string as an exact
    name.
13. **The gate is a check at entry and no exclusion**, as `series`' is. No
    action.

Also to fix: **the status passage has no pin.** Two tests hold it, one
on a fresh model's reads and one after a failed `init!`. The passage on
`modes` drops its clause on the table, which `modes` never reads.

**Owed to the docs**, as a third docs commit: `gather` on a tap set
checks neither a list's membership nor linearization's rule of one scalar
per tap, which §14.4 does not say. Finding 12's ruling may add to it.

**Its eleven mutants**: nine red, and the two survivors above. It
rechecked three of the builders' mutants, and their logs are honest.

**Not reached**: the first-call latency of `gather` and `get_mode`, the
gate under `live!`, `replay!` and an interrupt.

## 21. The seventh patch, the delta check, and the handover

**The seventh patch.** The second fixer, resumed, applied section 20's
rulings in `read_surface_tip`. Its delta is
`read_surface_tip_stage7.patch` beside this file, 442 lines, over the
sixth. All twelve fixes are in. `_store_leaf` now serves the three store
selectors. `_hand_read` gives the four reads their own `running` message.
A testset pins the status passage on a fresh model and after a failed
`init!`. Thirteen mutants are red, the reviewer's two survivors among
them. One reading: the `:port_shape` message recognises `signal` by its
spelling, `_signal_call`, since `signal` at an assembly and the face
selector there both carry `:assembly_face`. The reviewer would keep it,
and the coordinator accepts it.

**The delta check.** The reviewer, resumed, applied the seventh patch on
its own tree, `3a64923c` with the six, which holds both commits of
`code-rules`. Its verdict: the patch does what section 20 asks and can
land. Each fix checks, both survivors go red, and the delta brings no
fault. **On that tree, the landing tree, the gate reads 11 271 of
11 271**, the examples' runner 225 of 225, and the Documenter build
exits 0, on Julia 1.13.3.

Two leftovers, both wording, neither fixed:

- `series` and `logged` still give the roster's reason at `running`. The
  ruling scoped the change to the four reads.
- `signal` with the name left out at an assembly that exports nothing
  reads "the signals the table holds there are none; name one of them".
  The reviewer suggests "is an assembly that exports no output face". It
  is a message-sized fix the landing session may make, with its pin.

**The state at the handover.**

- Master is at the commit that adds this section. `origin/master` is at
  `eadfa9ed`: another session's push carried this increment's first docs
  commit and its notes up to `77d18b82`. The commits after are local.
- The docs are in: `032592cd` and `d1f23a64`.
- No code has landed. The seven `read_surface_tip_stage*.patch` beside
  this file are the increment. They apply in order with plain
  `git apply` on master.
- No agent is running. The fixer and the reviewer answered the session
  `read-surface` alone, at about 360k and 330k tokens, so a successor
  resumes neither.
- The real tree is free. `code-rules` and the inspector's session have
  committed their work and plan no further edit. Every session commits
  by pathspec, `git commit -m "…" -- <paths>`.

**What waits for the user.**

1. **A string name on `signal`** (section 20, finding 12). The
   coordinator recommends that `signal` take a string as an exact name,
   with no parsing, one method per source, so that `signal(sim, "plant",
   "y")` reads and `"pose.q[2]"` is refused as an unknown name. If ruled
   in, it is a small eighth patch with its tests, a line in Appendix B,
   D-488's bullet, and a look by a fresh reviewer.
2. **The commit shape.** The coordinator recommends two commits: the
   renames alone, which are stage 1, and stages 2 to 7 as one, since the
   fifth removes the leaf address the second adds.

**What the landing session does**, in order.

1. A third docs commit, small: §14.4 says that `gather` on a tap set
   checks neither a list's membership nor linearization's rule of one
   scalar per tap. Finding 12's text joins it if ruled in. Battery first.
2. Apply the patches on the real tree in the ruled shape. Before each
   commit run `linkify.jl` and the battery, then the routed runners.
   Stage 1's sweep once renamed inside a generated link definition that
   `linkify.jl` restores (section 14, finding 1).
3. The gate on the real tree, then the user's diff of the arc, then the
   push when the user asks.
4. Retire the bullet in `../../pending.md`. The inspector's side of
   section 7 waits for its next pin bump, as section 6 says.
5. Clear the scratch after the push, by `increment_rules.md` step 8:
   the worktrees `read_surface`, `read_surface_review`, `read_surface_tip`
   and `read_surface_review2`, and every file under
   `/Users/miguel/.julia/dev/Redstone.jl-worktrees/` whose name starts
   with `read_surface`. What the record rests on is first committed here:
   the probes `read_surface_fixer_probe_status.jl` and
   `read_surface_fixer2_probe_mode.jl` at least.

## 22. The landing session, and the user's rulings on what waited

A third session, `read-surface-handover`, took the landing on 2026-11-30.
The user ruled section 21's two points and one leftover, each as
recommended.

1. **`signal` takes a string as an exact name**, with no parsing
   (section 20, finding 12). `signal(sim, "plant", "y")` reads, and
   `"pose.q[2]"` is refused as an unknown name under the family `:signal`,
   with the names the table holds as candidates. The reason is a face name
   that holds a dot, which had only the spellings `Symbol("pose.v")` and
   `:var"pose.v"`, beside a path that is a string already. The cost
   accepted: a string is an address in a selector and an exact name here.
   Rejected: a method that refuses a string with a diagnostic, which exists
   only to refuse and keeps the `Symbol("…")` spelling, and the bare
   `MethodError`.
2. **The code lands as two commits**: stage 1 alone, the renames, and
   stages 2 to 7 as one, with the eighth patch folded into the second.
   Stage 5 removes the leaf address stage 2 adds, so a commit per stage
   would put code in the history that never shipped.
3. **The message of section 21's second leftover is fixed**, with its pin,
   in the eighth patch: `signal` with the name left out at an assembly
   that exports nothing says so, in place of "the signals the table holds
   there are none; name one of them".

**The docs.** `27312afd` carries §14.4's sentence on what `gather` on a
tap set does not check. The commit that adds this section carries ruling
1: §14.4, Appendix B, D-488's bullet and its rejected alternative.

**The eighth patch.** A fresh high-tier fixer built rulings 1 and 3 on
2026-11-30 in a new scratch worktree, `read_surface_land`, detached at the
scratch commit `82d569f3`, which is `0070c165` plus the seven patches. Its
delta is `read_surface_tip_stage8.patch` beside this file, 226 lines over
seven files. Its probes, logs and mutant scripts are in the scratch under
the prefix `read_surface_fixer3_`.

- `signal_addr` in `src/readers.jl` takes the name as a `Symbol`, an
  `AbstractString` or `nothing`, and converts a string once with
  `Symbol(name)`. No string is parsed. The three `signal` methods pass the
  name through.
- The `:port_shape` message for `signal` with the name left out splits on
  the candidates first. With none, an assembly "is an assembly that exports
  no output face" and a primitive "declares no output port".
- The docstrings of `signal` say "a `Symbol` or a string, matched whole",
  and the dotted example teaches the string.

**Its readings, each accepted by the coordinator** and endorsed by the
reviewer.

- A refused call prints the name as typed, `signal("p", "z")` for a string
  and `signal("p", :z)` for a `Symbol`, as the selectors print a leaf
  (`read_surface_fixer3_probe_messages.jl`). The alternative was to print
  the `Symbol` form for both.
- The name is an `AbstractString`, as the selectors take a leaf. `signal`'s
  path stays `String`, an older difference.
- The diagnostic's `field` holds the `Symbol`, which its type forces.

**The third cold review.** A fresh high-tier reviewer took the eighth
patch in the same worktree, with its probes and mutant copies in the
scratch under the prefix `read_surface_review3_`. Its verdict: no fault,
and the patch does what the two rulings ask on all three sources, with
nothing a `Symbol` name did changed (`read_surface_review3_probe.jl`, run
on the patched tree and on a clean export of `82d569f3`). It found four
things, each ruled to fix by the coordinator and applied by the fixer,
resumed.

1. No test passed a string that is not a `String`. A mutant narrowing the
   name to `String` survived. The pin reads the name as a `SubString` on
   each source.
2. No real read reached the new message. A mutant classing an assembly
   that exports nothing as `:signal` survived. The pin reads `signal` with
   the name left out at such an assembly and asserts the payload.
3. The new docstring sentence carried three points and got its "so"
   backwards. It is two sentences now.
4. A test comment no longer described the pin under it.

The reviewer, resumed, checked the delta: each fix does what it asked, and
both survivors go red. Seen and left alone: a string holding a NUL meets
Julia's `ArgumentError` from `Symbol(name)`, as `get_input_face` does, and
no name can hold one.

**The mutants.** The fixer's nine are red: the three methods narrowed to a
`Symbol`, a string parsed as an address, the call spelled through the
`Symbol`, a string skipping the feeder, the old message's arm, and the
reviewer's two survivors. The reviewer's own six read four red and two
survivors before the fixes, and it reran two of the fixer's with the same
figures.

**The landing**, on the real tree.

- Stage 1 landed as `5ad0fc7a`. On that tree the gate read 11 108 of
  11 108, the examples' runner 225 of 225, and the Documenter build
  exited 0.
- Stages 2 to 8 landed as `eeb3be37`. On that tree **the gate read 11 294
  of 11 294**, the examples' runner 225 of 225, and the Documenter build
  exited 0, on Julia 1.13.3. The battery was green before each commit.
- Stage 4's hunk in `../../companions/linearization_walkthrough.md` was
  left out. It restores a generated link definition that stage 1's sweep
  renamed, and `linkify.jl` had restored it before the stage 1 commit. The
  real tree then equalled `82d569f3` plus the eighth patch file for file,
  outside this folder.
- The logs are in the scratch under the prefix `read_surface_land_`.

**The probes kept.** Five probes the record rests on are copied beside
this file under their scratch names: `read_surface_probe_bare_primitive.jl`
(section 12), `read_surface_fixer_probe_status.jl` (section 18),
`read_surface_fixer2_probe_mode.jl` (section 19),
`read_surface_fixer3_probe_messages.jl` and `read_surface_review3_probe.jl`.

**Closed.** The user pushed the arc on 2026-11-30, with `origin/master`
at `d03667cc`. The bullet in `../../pending.md` is retired.
The scratch is cleared by `increment_rules.md` step 8: the worktrees
`read_surface`, `read_surface_review`, `read_surface_tip`,
`read_surface_review2` and `read_surface_land`, each read first and found
to hold only the landed patches or the superseded prototype, and every
file under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/` whose name
starts with `read_surface`. The agents' notes, the logs, the mutant
scripts and the patches cut against `8293a7fb` went with it, so a path
into the scratch in the sections above no longer resolves. The patches
cut against `8293a7fb` stay in this folder's history at `77d18b82`. The
inspector's side waits for its pin bump (section 6).
