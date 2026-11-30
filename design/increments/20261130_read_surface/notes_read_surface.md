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
and section 4 the positions dropped. Section 11 holds the state since the
user delegated the increment overnight: the docs draft, the coordinator's
rulings, and the worktree, patch and agent by path.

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
- D-407 says a new label set compiles nothing. That holds only since
  `_labeled`.

**Handed to the successor**, a second high-tier agent in the same
worktree: C10; stage 3 whole, after the probe
`read_surface_probe_bare_primitive.jl`; the full gate, the examples'
runner and the Documenter build; the mutants not run; the first calls of
`signal` and `state` timed again; the derivative at rest repeated; and
the two reports asked for under R1 and R9.

Also seen and left alone: a `tail -f` from nine days ago on
`Redstone.jl-worktrees/descriptor_fix_notes/mutants.log`, another unit's
file that no longer exists.

