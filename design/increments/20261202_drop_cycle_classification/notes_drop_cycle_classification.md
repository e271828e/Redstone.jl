# Notes: drop the cycle classification

The increment that removes the feedthrough tracer and the verdict it gave
a refused cycle. The build still finds the cycle, names its cluster and
refuses the tree. The item is the bullet "Drop the cycle classification"
of `../../pending.md`, and the decision is D-493. This file holds the
user's rulings with their reasons, what the amendment changed, what the
code and the records still owe, and the inspector's share. When the
prototype settles it becomes the increment's record.

## 1. The state on 2026-12-02

- The amendment is landed as `bf8471b9`, with this file: §5.4, §5.5, §7.2, §9.4, §10.2,
  §13.8, §13.9, Appendix C and the glossary in `../../spec.md`, D-493 with
  the supersessions and the annotations in `../../log.md`, and
  `../../pending.md`.
- The prototype is settled, and it is the implementation. A high-tier
  agent built it in the scratch worktree
  `../Redstone.jl-worktrees/drop_cycle_classification`, cut at `977c054b`.
  Its patch is `drop_cycle_classification_tip.patch` in this folder, taken
  against `977c054b`, and it applies unchanged at `7ec9ebb5`.
- The user was away on the night of 2026-12-02 and delegated it to the
  coordinator, the session `redstone-jl-de`, which took the handover of
  section 8. Section 9 holds the coordinator's readings, each marked as
  its own and none the user's. No reading changes the spec or the log, so
  no docs commit precedes the code.
- Sections 10 to 15 are the increment's record. Section 4's sizing and
  section 6's list were written before the prototype, and sections 10 and
  11 replace them.
- The record is committed as `e059aa1b`, the code as `c43bef0a` and the
  review's fixes as `e546b4b8`, all on master and unpushed. The cold
  review is done and its reviewer signed off on the arc
  `c43bef0a..e546b4b8`. Section 16 is the review's record.
- The user pushed master to `75aa0c9f` on 2026-12-02, and step 11 is
  done. Section 18 records the close. The increment's bullet is retired
  from `../../pending.md`, and an unordered item there points at the
  questions of section 17, which stay open.
- Next: steps 12 to 14 of section 8, in `RedstoneInspector.jl`, from the
  bullet filed there.

## 2. The user's rulings

Each is the user's, made in conversation on 2026-12-01 and 2026-12-02,
with the reason given at the time.

1. **The build names a rejected cycle and passes no verdict on it.** The
   user's words for the feature were the coordinator's: "artificial,
   unless it is real". A dead hop is a claim about every path through a
   member's stage-2 function, and a trace sees the paths it ran. Structure
   already presumes every hop alive, so a dead hop was the tracer's only
   news and the one claim it could not back. D-491 enumerated `Bool` and
   enum leaves, and a number, the state, the time and a `Symbol` admit no
   enumeration. D-491 also let a loop artificial under every reachable
   mode read real, so both labels carried a caveat. The verdict chose only
   the remedy's text. The alternatives were to keep the tracer and report
   observations, and to schedule on declared feedthrough. D-493 records
   both.
2. **The message names every exit.** No verdict picks one. It keeps the
   state, the `y_state` port and the `UnitDelay` with its caveat, and adds
   one clause: a member whose stage 2 does not use the input on the loop
   calls for a narrowed contract or a split. The text proposed is today's
   unclassified form plus "; if a member's stage 2 does not use the input
   on the loop, narrow the neighbor's contract or split that member
   (§5.4)". Messages are presentation (D-058), so the prototype may
   reword it.
3. **§5.4 keeps the hop-by-hop definition as the author's test.** The
   concept is sound and only the instrument goes. The glossary keeps "hop
   / dead hop".
4. **The core goes first, then the inspector at its pin bump, both before
   the first release.** Removing three descriptor fields is free of users
   now and a break after the announcement. Adding a verdict back later
   would be a minor bump.
5. **§9.4's tracer activation goes with the scalar.** It was a whole-model
   run at the tracer's scalar, recorded and never built, with no other
   consumer.
6. **The format moves to 2.0.** D-483 binds the bump rules from the
   inspector's first release, and v0.1.0 to v0.1.3 were tagged on
   2026-11-30. The user asked what staying at 1.0 would lose, neither
   package being registered or announced. The answer: one pairing breaks,
   a 0.1.x page reading a cycle failure from a later core, where
   `cycle.traced.map` and the loop over `cycle.dead` throw, the page
   validating the header alone. Staying would also need D-483 amended.
   The bump costs one constant in each repo, and D-483 had accepted that
   the format may stand at 2.0 or later at Redstone's release. No breaking
   change had reached the format since 2026-11-30, so this is the rule's
   first use.

## 3. What the amendment changed

- `../../spec.md`. §13.8 is retitled "Cycle diagnosis" and keeps its part
  on detection and naming. One new part says that the diagnostic passes no
  verdict, that the message names every exit and that the payload carries
  the members and the wires. §5.4's test takes its bold and D-493. §5.5's
  last paragraph, §7.2's list of consumers, §9.4's paragraph on the tracer
  activation and §10.2's sentence lose the tracer. §13.9's header reads
  2.0, and its `cycle` and Appendix C's row carry the members and the
  wires. The glossary loses "feedthrough tracer".
- `../../log.md`. D-493 is new. D-245, D-349 and D-491 are superseded by
  it. D-012, D-140 and D-343 take an annotation each.
- `../../pending.md`. The bullet of this increment is new. Three things
  left it, the tracer being their only cause:
  - The item "The cycle classifier's guard swallows a diagnostic of the
    prefix". Without the classifier no guard runs in the cycle's failure
    path. The build then throws the cycle and meets the root input's
    refusal on the next build, as it does for any two refusals of
    different steps.
  - The rewording of a structural verdict as "presumed real", on the item
    about the `§` references in messages.
  - Two sentences naming `src/tracer.jl`: the two catches of `_classify`
    on the Julia 1.15 item, and `_face_value` on the `probe_value` item.

## 4. What the code owes

The sizing is the coordinator's, read from the tree at `e1d60c3b` and not
measured by a diff.

- `src/tracer.jl` goes whole, 491 lines. No name of it is used elsewhere
  except `_classify`, called once in `_cycle_diagnostics` of
  `src/build.jl`, which then loses the four arguments that fed it.
  `_probe_direct!` stays, the nominal probe calling it.
- `src/Redstone.jl` loses the include and `using Random`, and
  `Project.toml` the `Random` dependency, which nothing else uses.
- `src/diagnostics.jl`. `AlgebraicCycle` keeps `members` and `wires`.
  `_hop`, `_modes` and `_cycle_hint` go, and `message` is one sentence.
- `src/descriptor.jl` and `src/descriptor.json`. The `cycle` carries
  `members` and `wires`, `DeadHop` and `TracedMember` go, and
  `DESCRIPTOR_FORMAT` reads 2.0.
- `src/library.jl`. Four docstrings say "classified artificial" or
  "classified real": `PID`, `DiscretePID`, `LQRTracker` and
  `DiscreteLQRTracker`. What each says about which input the direct law
  reads is worth keeping as prose.
- `src/declare.jl`. The docstring of `invoke_declaration` names the
  sampled `_trace_direct` among the bare reads.
- `test/test_build.jl`. Of its 26 cycle testsets, the four on detection
  and naming stay, trimmed of the verdict's fields. `test_library.jl`,
  `test_diagnostics.jl`, `test_descriptor.jl` and
  `examples/test/test_longitudinal.jl` hold the rest. Ten fixtures of
  `test/fixtures.jl` serve the tracer's tests alone.
- `README.md` and `docs/src/index.md` print a sample message with its
  verdict. `docs/src/tutorial/engage.md` prints two cycle messages live.
- `../../code_map.md`, `../../rules/code_rules.md` and nine companions
  mention the tracer or the verdict, the `PID` and LQR pages most.

## 5. The inspector's share

It lands at the next pin bump, under `RedstoneInspector.jl/AGENTS.md`.
The inspector pins the core at `ecae8cb9`, so nothing there breaks before.

- The schema's copy and the generated `descriptor.d.ts`, and the format's
  major.
- The dead hop's chord and cross in `diagnostics.ts`, `Canvas.svelte` and
  `size.ts`, and the chord's entry in the help legend.
- The loop row's tracing modes and its "presumed" mark in `Drawer.svelte`.
- The fixture `failure_dead`, which loses its purpose, and the other
  three failure fixtures, regenerated.
- Three unit tests of `diagnostics.test.ts`, the chord's test in
  `overlay.spec.ts`, the members' test in `drawer.spec.ts` and two lines
  of `help.spec.ts`.
- `visual_grammar.md`, `glossary.md`, `failure_descriptor.md`, `MAP.md`
  and the README's diagnostics screenshot.

Two things there are not the tracer's and stay: the Order tab's "presumed"
feedthrough edges, which are the structural graph, and the `Traced` routes
of `routes.ts`, which are wire routes.

## 6. Not verified

- The matches in `test/test_trace.jl`, `test/test_leaves.jl` and
  `test/test_continuous.jl`.
- Whether the gate's pinned counts and the `Dual` sweep's move.
- The inspector's rules for a pin bump, which this session did not read.

## 7. Out of scope

- Declared feedthrough feeding the schedule, D-493's third rejection and
  the base for a later design.
- The reports and the records of increments 36 and
  `20261201_classifier_selector`, which stay as history.

## 8. The handover on 2026-12-02

The session that settled the design and landed the amendment hands over
before the prototype, at about 273k tokens of context and with no agent
launched. The successor reads this file, the bullet of `../../pending.md`,
`AGENTS.md` and the rules it names, never the old transcript.

### The state at the tip

- Master's tip is the commit that adds this section, on `861e4610`, with
  nine commits unpushed. This increment's commits are `bf8471b9` and that
  one. The commits between them belong to the staged write's increment,
  another session's.
- This increment has no worktree, no branch, no probe, no log and no
  agent.
- Every ruling is in section 2, and D-493 and §13.8 state the design. No
  ruling lives elsewhere. The message's wording in ruling 2 is proposed,
  not final.

### The peer session

- The session `tutorial-findings` runs the staged write's increment
  (D-492, D-494) on the same working tree. The two sessions agreed a
  protocol: each messages the other before it edits `design/spec.md`,
  `design/log.md`, `design/pending.md` or `design/companions/`, and before
  it applies a patch to the real tree, and reports the commit's hash
  after. Each stages explicit paths only.
- It addresses this increment's coordinator as `redstone-jl-3f`, the old
  session. The successor announces itself to it first.
- Its review fixes are being built in
  `../Redstone.jl-worktrees/staged_write_refusal_fix`. The patch touches
  `src/dataplane.jl`, `src/sim.jl`, `src/roster.jl`,
  `test/test_roster.jl`, `test/test_dataplane.jl`, `design/code_map.md`
  and `design/companions/inbound_periphery_walkthrough.md`. It will report
  the fix commit's hash, and this increment's worktree is cut at that
  commit or later. Its commit `850274ae` already added two message arms
  to `ArgumentInvalid` in `src/diagnostics.jl` and rows to the rendering
  testset of `test/test_diagnostics.jl`.
- The next free entry was D-495 at the handover. Read `../../log.md`
  before taking a number.

### The steps left

The pipeline is `../../rules/increment_rules.md`'s. Step 1, the
amendment, is done.

2. Cut the scratch worktree at the peer's fix commit.
3. The prototype, by a high-tier agent, from section 4, with the gate and
   the examples' runner in the worktree.
4. The readings round, in one message to the user. Expected at least:
   the message's final wording; the prose of the four library docstrings;
   which trimmed tests keep a pin, the library's loops through `Switch`
   and `Select` and chapter 9's bypassed cycle among them; whether the
   tutorial's pages say "real" or "artificial" of a printed message; and
   the gate's pinned counts.
5. The record, shown to the user before anything lands.
6. A docs commit for the readings, if a ruling changes the spec or the
   log.
7. The code commit on the real tree, after a message to the peer, with
   the record and the patch in this folder.
8. The cold review, by an independent high-tier agent.
9. The fixes as one commit, and the reviewer's check of the delta.
10. The user's diff check, then the push.
11. The bullet of `../../pending.md` retired and the scratch cleared. The
    coordinator then hands the inspector's share on. It reads
    `RedstoneInspector.jl/AGENTS.md`, files the work where that repo's
    rules put it, a bullet of its `design/pending.md` if they ask for
    one, and gives the user the first prompt of the inspector's session,
    with the core's pushed hash and section 5 here. That session starts
    soon after the push: the hosted page stays at 0.1.3 until the
    inspector's release, and it fails while drawing a cycle that the new
    core wrote.
12. In `RedstoneInspector.jl`, under its own `AGENTS.md`: the pin bump,
    with the schema's copy, the generated types and the format's major.
13. There, the removal of section 5's list.
14. There, a release, so that the hosted page reads format 2.0.

Steps 3, 8 and 9 are long agent runs. The user watches the usage they
cost, so the coordinator asks before launching each. Step 10 is the
user's and nothing is pushed overnight, and steps 12 to 14 follow the
push, so none of them runs unattended.

## 9. The coordinator's readings, 2026-12-02

The user delegated the night under `../../rules/increment_rules.md`. Each
reading below is the coordinator's, taken on the prototyper's report, with
its reason. None is the user's, and each awaits the user's check at step
10. The prototyper's own account of each seam is
`probes/notes_prototype.md`.

1. **The message says "narrow that member's contract or split it".** The
   message is, whole: "algebraic loop among `a`, `b`: a/y → b/u, b/y → a/u
   — break it with a state, a `y_state` port, or a `UnitDelay`, which
   makes the signal discrete, sampled every base tick and held in between
   (§5.5); if a member's stage 2 does not use its input on the loop,
   narrow that member's contract or split it (§5.4)". Ruling 2 proposed
   "narrow the neighbor's contract or split that member". In §5.4 the
   neighbor is the component that consumes an input only in a fallback
   branch, which is the member the clause already names. "The neighbor's"
   would send the reader to another component. The old hint had the same
   fault, naming one member as both the split's target and the fallback's
   consumer. Rejected: the proposal as worded. Reading 11 amends the
   clause's condition after the review.
2. **The four library docstrings keep which input the direct law reads
   and drop the verdict.** `PID` and `DiscretePID` say that a tracking
   input wired from a memoryless clamp of the component's own `u` is
   refused as an `AlgebraicCycle`, though `y_direct` does not read `v`.
   `LQRTracker` and `DiscreteLQRTracker` say that `y_direct` reads `z_ref`
   and not `v`. All four say that a parameter port computed memorylessly
   from `u` closes a cycle too. The prototyper checked each read claim
   against the stage bodies. `DiscretePID`'s old text said "classified
   real", the structural trace's verdict on a discrete member, of a loop
   that §5.4's test calls artificial. Rejected: dropping the read clauses, which
   section 4 asks to keep.
3. **A test that pinned a verdict on a real component keeps the refusal
   as its pin, with the wires where it had them.** The library's loops
   through `Switch` and `Select` stay, retitled "is refused whatever
   `select` reads" and "whatever the leg", with members and wires: they
   are the case the verdict was about, and they now pin that the build
   evaluates no hop. The PID clamp, the scheduled `Kp`, the discrete PID
   clamp, the trackers and the cascade keep refusal and wires. The
   scheduled `Ki`, the standby siblings and fifteen one-line checks keep
   `d isa AlgebraicCycle`. The examples' chapters 6 and 9 keep the refusal
   and the member sets. Rejected: dropping these testsets, which would
   leave the docstrings of reading 2 with no test behind them.
4. **`test_build.jl` keeps its four testsets on detection and naming and
   gains two trimmed pins.** One refuses a loop through a hop that stage 2
   does not route, on `DerivativeFed`, and asserts
   `fieldnames(AlgebraicCycle) == (:members, :wires)`, the direct pin of
   "nothing else" in §13.8. The other refuses a cycle among discrete
   members. Twenty-one testsets go as the tracer's alone. Rejected: no
   added pin, which would leave the presumption of §5.3 on a dead hop
   untested once the verdict's tests go.
5. **`engage.md` says which exits the message lists and why the page
   takes the delay.** The paragraph after the printed messages reads:
   "Each diagnostic names a loop's members and its wires, then the ways to
   break it. The first three put a state on the loop. The last two, a
   narrower contract or a split, serve a member whose `y_direct` does not
   use the input on the loop. Each controller here is such a member, since
   it reads `v` only when it updates its integral term. But both remedies
   change the controller's code, and `DiscretePID` is the library's."
   The old second sentence, "Every one of them puts a state on the loop",
   is false of the new message. The page's loops enter each controller at
   `v`, which `DiscretePID`'s `y_direct` does not read, so by §5.4's test
   they are artificial, and a page that lists the two remedies without
   saying whether they apply here leaves the reader's first question
   open. The coordinator split the prototyper's last sentence in two. The
   prototyper checked the paragraph against the roadmap's rules for the
   pages and added the glossary link on "contract" that rule 19 asks for.
   No page says "real" or "artificial" of a printed message. Rejected: one
   sentence naming the five exits and no more. This is the reading the
   coordinator would most have asked the user about, the prose being the
   tutorial's. Reading 11 amends the third sentence after the review.
6. **No pinned count moves.** The `Dual` sweep's skipped count stays at
   63, its floor of 90 covered holds at 144, and `DUAL_PINNED` and
   `NOMINAL_PASSTHROUGH` are unchanged. Section 11 has the figures.
7. **`code_rules.md` loses the caveat on a cluster of discrete members
   and `tracer` in the routing table, and `brief_rules.md` keeps its rule
   reworded.** Without a tracer a discrete cluster is no trap. The naming
   rule's example `T = Tracer{true}` becomes
   `T = ForwardDiff.Dual{TrimTag,Float64,N}`, real code in `src/trim.jl`.
   The brief rule reads "\"Closes a cycle as X does\" is probed per port,
   by building the loop", since the lesson on ports outlives the verdict.
   Rejected: deleting the brief rule.
8. **What served the tracer alone goes with it.** `_outputs` loses its
   `mstores` parameter, twenty-two fixtures leave `test/fixtures.jl` and
   `BareMute` leaves `test_build.jl`. `DerivativeFed`, `PinnedGain`,
   `TypedGain` and `Gear` stay, other tests using them. `DerivativeFed`'s
   docstring drops "artificial at port level", the removed message's
   phrase, for "artificial by §5.4's test". The schema's header sentence
   mirrors §13.9. A companion that uses "artificial" for §5.4's concept
   keeps the word, and one that recorded a build verdict loses it.
9. **Every `# COV_EXCL_LINE` the tracer could have been the only runner of
   still runs in the gate.** The check was the coordinator's request.
   Of the 61 marked lines in `src/`, `probe_value(::Type{Bool})` in
   `src/declare.jl` was the one candidate. A recording override,
   `probes/probe_bool_cov.jl`, counted 30 calls in `build` and 57 in
   `library` from surviving testsets, so no test was added.
10. **The peer's push stops at its own tip.** `tutorial-findings` said it
    would push master on the user's word for its increment. The
    coordinator asked it to push `7ec9ebb5:master` and nothing above, so
    that no commit of this increment is published before the user's diff
    check. It agreed, and it will name `bf8471b9`, `a40a5b42` and
    `2cfd9ff4` to the user first, the docs commits of this increment that
    sit below its tip.
11. **The message says "route", after the review.** The clause reads "if
    a member's stage 2 does not route its input on the loop to its output
    on the loop, narrow that member's contract or split it (§5.4)". Ruling
    2's proposal and the prototype said "does not use its input on the
    loop". §13.8 and D-493 say "does not route the looped input", and
    §5.4 defines the hop from a face to a port. "Use" is narrower: a
    member whose `y_direct` uses the input for another output, and does
    not route it to the port on the loop, is §5.4's case for the split,
    and the old clause told its author that neither remedy applied. The
    reviewer's `review/probe_split_case.jl` shows it. `engage.md`'s third
    sentence follows: "serve a member whose `y_direct` does not route its
    input on the loop to its output on the loop". Rejected: keeping
    "use", which is shorter and was the user's proposed word. The
    message conforms to the spec's sentence, and the spec is unchanged.
12. **`_probe_direct!` stays, and its folding is put to the user.** The
    review found that the function was factored out of `probe_stage2`'s
    loop for the classifier, in `ba0e17b6`, and now has one caller. The
    coordinator did not fold it back: it serves the nominal probe, so it
    is no remnant of the tracer, and a refactor is the user's to approve.
    Section 17 has its scope and cost.

## 10. The shape built

The patch changes 27 files, with 171 insertions and 1429 deletions. It
adds no file.

- `src/tracer.jl` is deleted, 494 lines.
- `src/Redstone.jl` loses the include and `using Random`, and
  `Project.toml` the `Random` dependency. Nothing in `src/`, `test/`,
  `examples/` or `docs/` uses it. The untracked root `Manifest.toml`
  still lists `Random` among Redstone's own dependencies, and Pkg warns
  that the project has changed since the manifest was resolved, until a
  `Pkg.resolve()` on each machine.
- `src/build.jl`. `_cycle_diagnostics(structure, edges, remaining)` loses
  the four arguments that fed `_classify` and pushes the cycle as built.
  `_outputs` loses `mstores`, and `_nominal` calls it so.
  `_probe_direct!` stays, with one caller.
- `src/diagnostics.jl`. `AlgebraicCycle` has the fields `members` and
  `wires`. `_hop`, `_modes`, `_cycle_hint` and `_BREAK_CYCLE` go, and
  `message` is one expression.
- `src/descriptor.jl` and `src/descriptor.json`. `_cycle` writes `members`
  and `wires`. `DESCRIPTOR_FORMAT` is `(major = 2, minor = 0)`. The schema
  takes `const 2`, a `Cycle` of two required properties with
  `additionalProperties` false, and loses `DeadHop` and `TracedMember`.
- `src/library.jl`, four docstrings and one false sentence in each of two
  design comments. `src/declare.jl`, one clause of `invoke_declaration`'s
  docstring.
- `test/`. `fixtures.jl` loses 22 names and `imports.jl` two.
  `test_build.jl` loses 21 testsets and gains two. `test_library.jl`,
  `test_diagnostics.jl`, `test_descriptor.jl` and
  `examples/test/test_longitudinal.jl` are trimmed.
- `README.md` prints the new message. `docs/src/index.md` is generated
  from it by `docs/make.jl`. `docs/src/tutorial/engage.md` takes reading
  5's paragraph.
- Section 14 lists the design files.

The hits of section 6 in `test/test_leaves.jl` and
`test/test_continuous.jl` are Julia's and the port classification's, and
`test/test_trace.jl` has none. `classify`, `classify_tier` and
`classify_bundle_field` are other mechanisms and stay.

## 11. Measurements

Every figure is the prototyper's, from the worktree at `977c054b` plus the
patch, on Julia 1.13.3.

- **The gate**, under the flags of `../../rules/code_rules.md`: 11219 of
  11219. The base, re-measured in an export of `977c054b`, is 11385 of
  11385. The 166 lost are in four files, read off the suite's own totals
  (`probes/base_files.txt`, `probes/new_files.txt`): `build` 561 to 436,
  `library` 3555 to 3541, `diagnostics` 1131 to 1115 and `descriptor` 936
  to 925. Every other file is equal.
- **`build`, 125 fewer.** The 21 dropped testsets held 131, the two added
  pins hold 7, and the bare-port loop loses 1.
- **`library`, 14 fewer**, one verdict line each: three on `Select`, one
  on the PID clamp, two on scheduled parameters, one on the discrete
  clamp, two on standby, four on the trackers and one on the cascade.
- **`diagnostics`, 16 fewer.** Two classified occurrences leave the kinds
  loop at 3 each, one spot check goes, and the rendering block falls from
  10 to 1.
- **`descriptor`, 11 fewer.** The real loop's two verdict lines become
  one pin on the keys, and the artificial, `TypedGain` and unclassified
  blocks go.
- **`Pkg.test()`**: 11219 of 11219.
- **The examples**: 339 of 339, against 340 at the base. The one lost is
  chapter 9's `isempty(cycle.dead)`.
- **The docs**: `docs/make.jl engage` and the whole site's build both exit
  0. The page prints the two messages in the new wording.
  `probes/readme_probe.jl` runs the README's quick start and prints the
  README's line exactly.
- **The battery**: `linkify` a no-op, `check_refs`, `check_rows`,
  `check_glossary --strict` and `check_bold` clean.
  `docstring_roster.jl` reports nothing.
- **The `Dual` sweep**: 156 covered, 63 skipped and 113 refused at the
  base; 144, 63 and 111 after. Twelve removed zero-argument fixtures
  built and two were refused. The four removed parametric fixtures are
  `UnionAll`s the sweep never saw, so the pinned 63 stands.

## 12. What the tests pin, by property

Each mutant is an edit of `src/` in the worktree, run alone and reverted.
`probes/mutant.py` holds them by name and `probes/run_mutants.sh` runs
them.

- `test_build.jl`, "an algebraic loop is a build error" (§5.5): the
  carrier, the members and the wires. Mutant `nosort`, which drops
  `sort!(wires)` in `_cycle_diagnostics`: red.
- "each cluster is one diagnostic and the tail is in none" (§13.8,
  D-012). `nosort`: red.
- "a self-wire is a one-member cluster with its wire" (§13.8). Mutant
  `selfloop`, which drops the self-edge clause of the SCC filter: red.
- "a tangle is one cluster with every wire among its members" (§13.8,
  D-012). `nosort`: red.
- Added by the review's fixes: "two clusters joined by a one-way wire are
  two diagnostics, the wire in neither" (§13.8, D-012), six assertions
  from `Sum` and `Gain`. Mutant `tarjan_cross`, which turns `_tarjan`'s
  `elseif successor in on_stack` into `else`: red, and it survived the
  suite before the testset.
- New: "a loop through a hop stage 2 does not route is refused all the
  same, and carries no verdict" (§5.3, §13.8, D-493). Mutant `field`,
  which gives `AlgebraicCycle` a `classification` field: red.
- New: "a cycle among discrete members is refused as any other" (§5.5,
  §13.8). Mutant `discrete_edges`, which skips a discrete consumer's
  edges in `_outputs`: red.
- "a loop through bare ports is named on the default faces" (§13.8,
  D-437). `nosort`: red.
- `test_descriptor.jl`, "a failure past the structure step carries the
  whole structure and the cycle as data" (§13.8, §13.9, D-434):
  `keys(cycle) == (:members, :wires)`. Mutant `descriptor_key`, which
  writes a `classification`: red, and the schema refuses it on the round
  trip.
- `test_descriptor.jl`, the format's version at two sites, and the
  schema's `const 2`. Mutant: `DESCRIPTOR_FORMAT` back to 1. Run by the
  reviewer: red, 79 failures.
- `test_diagnostics.jl`, the rendering testset's "the cycle's one form"
  (§5.5, §13.8, D-493): the whole message by `==`. Mutant `no_ladder`,
  which drops the last clause: red. Reading 11 changed the clause, so
  `probes/mutant.py`'s `no_ladder` matches the code at `c43bef0a` and not
  after. Restoring the old clause alone turns the pin red too.
- `test_library.jl`, the testsets of reading 3 that pin wires. `nosort`:
  14 failures.
- The refusals pinned by `isa` alone, and the examples' two chapters.
  Mutant: the stall never throws. Run by the reviewer: red, 1 failure and
  30 errors.

The prototyper left unbuilt a mutant that evaluates hops again and drops
an unrouted edge in `_outputs`. The reviewer built it, and it turns the
tangle's and the `DerivativeFed` testsets red.

## 13. Probes the record keeps

In `probes/` of this folder, copied from the scratch
`../Redstone.jl-worktrees/drop_cycle_classification_probes/`:

- `notes_prototype.md`, the prototyper's notes, with each figure's
  command.
- `mutant.py` and `run_mutants.sh`. Their paths name the scratch
  worktree.
- `base_files.txt` and `new_files.txt`, the suite's totals per file at
  the base and with the patch.
- `readme_probe.jl` and `probe_bool_cov.jl`.

## 14. Bookkeeping

- `../../code_map.md`. The `src/tracer.jl` entry goes, `tracer` leaves
  the include order, the `src/build.jl` bullet on `_probe_direct!` loses
  the classifier, and the Spec lines of `src/descriptor.jl` and
  `src/diagnostics.jl` take D-493.
- `../../rules/code_rules.md` and `../../rules/brief_rules.md`, by
  reading 7.
- Six companions: `pid_anti_windup.md`, `lqr_tracker.md`,
  `linear_systems.md`, `library_inventory.md`, `examples_inventory.md`
  and `longitudinal_aircraft.md`. `flight_case_studies.md`,
  `migration_outline.md` and `fused_evaluation_lineage.md` use
  "artificial loop" for §5.4's concept and stay.
- `../../pending.md`. The bullet of this increment carries the stage
  reached, and it retires at step 11.
- The spec, the log, the reports and the other increments' folders are
  untouched.

Seen and left by the prototyper: `_probe_direct!` has one caller and
could fold into `probe_stage2`'s loop, and the comment "A real loop" in
`test_descriptor.jl` uses §5.4's word of a loop that is real.

## 15. The cold review's charter

The reviewer reads this file, D-493, §5.4, §13.8, §13.9 and Appendix C's
row, then the code commit's diff. Its stance is open, its probes sit
outside the tree, and an empty review is acceptable.

- **The removal is whole.** No name of `tracer.jl` is left in `src/`,
  `test/`, `examples/`, `docs/src/` or `README.md`. No helper, import,
  field, fixture or comment is left that served the tracer alone. The
  principle is D-493's "the build evaluates no hop", and the sweep is for
  every other place that still presumes a verdict, `src/show.jl` and the
  docstrings Documenter prints among them.
- **Nothing else went with it.** Of the 166 assertions lost, none pinned
  a property that outlives the tracer: the nominal probe's handling of a
  throw and of an interrupt, `probe_value`'s chain, the bare port's
  default faces, the unions.
- **The code conforms to the amended spec**: the payload, the message
  against each sentence of §13.8's second part, the descriptor's `cycle`
  against §13.9 and Appendix C, the schema against the writer, and the
  format's 2.0 at every site.
- **The pins hold.** It builds the mutant section 12 leaves unbuilt, the
  two it lists as not run, and a broken SCC decomposition, each alone on
  a scratch copy.
- **The prose is true of the code**: the four library docstrings against
  the stage bodies and `../../rules/docstring_rules.md`, the README's
  line against a run, `engage.md`'s paragraph, the six companions and
  their probe tables, `code_map.md` and the two rules files.
- **The runs**: the gate on Julia 1.13, `Pkg.test()`, the examples'
  runner and the whole site's docs build.

Acceptable survivors: a refusal pinned by `isa` alone, where the wires
are pinned by a sibling testset. Out of the review's reach: the
inspector's share, the reports, and declared feedthrough.

## 16. The cold review and its fixes, 2026-12-02

An independent high-tier agent reviewed `c43bef0a` in the scratch
worktree `../Redstone.jl-worktrees/drop_cycle_classification_review`. Its
notes, its three probes and its mutant scripts are in `review/` of this
folder, and the fixer's patch is `fix/drop_cycle_classification_fix.patch`.

**Its verdict.** The removal is whole, and the code builds and runs
green. No name, helper, import, field or fixture is left that served the
tracer alone. Of the 166 assertions that left the suite, none pinned a
property that outlives the tracer: it read the 21 dropped testsets, the
trimmed blocks and the 22 removed fixtures. The pins of section 12 hold.

**Its runs**, on Julia 1.13.3, the floor `Project.toml` declares, at
`c43bef0a`: the gate 11219 of 11219, `Pkg.test()` 11219 of 11219, the
examples 339 of 339, the whole site's docs build and the battery clean,
and the README's quick start printing the README's line byte for byte.

**Its findings and the coordinator's rulings.**

- F1, an untrue sentence. The message's clause said "use" where §13.8
  says "route", and so missed §5.4's split case. Accepted, as reading 11.
- F2, a missing test. A broken Tarjan, the mutant `tarjan_cross`, passed
  the suite and the examples, and under it a cluster that feeds another
  goes unreported. No test had two clusters joined by a wire. The gap is
  older than this increment. Accepted: one testset in `test_build.jl`.
- F3, a testset name of `test_descriptor.jl` that said "at version one"
  over an assertion of 2.0. Accepted.
- F4, `_probe_direct!`'s single caller. Not applied, as reading 12.
- F5, a heading comment of `test/fixtures.jl` that filed two gains under
  the cycle's fixtures. Accepted: the gains take a heading of their own.
- F6, bookkeeping: the stage on the bullet of `../../pending.md`, and
  section 10's sentence on the manifest. Both corrected with this
  section.

**Its mutants.** `hop_eval`, `format1`, `nothrow`, `one_cluster`,
`frame_interrupt` and `no_ladder` turned a test red. `tarjan_cross`
survived, and F2's testset is its test. It did not rerun `field`,
`discrete_edges`, `selfloop`, `nosort` and `descriptor_key`, which edit
the pinned expression directly.

**The fixes.** A fresh high-tier agent made them in
`../Redstone.jl-worktrees/drop_cycle_classification_fix`, and they landed
as `e546b4b8`: seven files, 31 insertions and 10 deletions. Its gate gave
11225 of 11225, six over 11219 for the new testset, and the examples 339
of 339. The `Dual` sweep is unchanged at 144, 63 and 111, the testset
using existing fixtures. On the real tree `build diagnostics descriptor`
gave 2482 of 2482.

**The delta check.** The reviewer, resumed, read `e546b4b8` and signed
off on the arc `c43bef0a..e546b4b8`. It restored the old clause alone
and the rendering pin turned red. It applied `tarjan_cross` alone and
the new testset turned red. `review/probe_split_case.jl` now reads a
message that is true of its model.

## 17. What waits for the user

The night's work stops before step 10 of section 8. Nothing is pushed.

**The commits**, on master above the peer's `7ec9ebb5`:

- `e059aa1b`, the record, the prototype's patch and its probes.
- `c43bef0a`, the code of D-493.
- `e546b4b8`, the review's fixes.
- The commit that adds this section, with the review's and the fix's
  records.

`bf8471b9`, `a40a5b42` and `2cfd9ff4` are this increment's earlier docs
commits and sit below `7ec9ebb5`. The peer's push carries them, and it
names them to the user first.

**The questions the coordinator would have asked.**

1. The message's last clause, readings 1 and 11. Its final wording is
   the coordinator's and the reviewer's, not ruling 2's proposal.
2. `engage.md`'s paragraph, reading 5. It tells the reader that the
   page's own loops are of the kind the last two remedies serve, and why
   the page takes a delay all the same.
3. `_probe_direct!`, reading 12. Folding it into `probe_stage2`'s loop
   touches about 25 lines of `src/build.jl` and one bullet of
   `../../code_map.md`, changes no behavior, and takes the gate as its
   check.
4. §5.4's fallback archetype. An input a member consumes only in a
   fallback branch is routed in that branch, so by the hop's definition
   the hop holds and the loop is real, yet §5.4 gives it as the first
   case of the contract's rung. The reviewer raised it under F1. It is a
   question on §5.4's wording and no code depends on it.
5. Which tests keep a pin, readings 3 and 4, and the test F2 added, which
   pins a property this increment did not touch.
6. The real tree's untracked `Manifest.toml` wants one `Pkg.resolve()`,
   which the coordinator did not run on a file the peer session shares.

**The steps left** are 10 to 14 of section 8. At step 11 the coordinator
reads `RedstoneInspector.jl/AGENTS.md`, which no session of this
increment has read.

**The scratch**, all under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/`
and cleared at step 11:

- `drop_cycle_classification` and `drop_cycle_classification_probes`,
  the prototyper's. The worktree holds the prototype uncommitted at
  `977c054b`.
- `drop_cycle_classification_review` and
  `drop_cycle_classification_review_probes`, the reviewer's, clean at
  `e546b4b8`.
- `drop_cycle_classification_fix` and
  `drop_cycle_classification_fix_probes`, the fixer's. The worktree holds
  the fix uncommitted at `c43bef0a`.

The logs of the two runs on the real tree are `realtree_suite.log` and
`realtree_examples.log` in the prototyper's probes, and
`realtree_subset.log` in the fixer's.

## 18. The push and the close, 2026-12-02

- The user diff-checked the arc and pushed master,
  `e91a9278..75aa0c9f`. The push carried the peer's `7ec9ebb5` as well,
  so the peer did not run its own.
- The user deferred the questions of section 17, saying that none affects
  the inspector's share. They stay open, and the unordered item "The
  cycle diagnosis's open questions" of `../../pending.md` points at them.
- The bullet "Drop the cycle classification" is retired from
  `../../pending.md`.
- The scratch is cleared. The coordinator compared the uncommitted diffs
  of the prototyper's and the fixer's worktrees with
  `drop_cycle_classification_tip.patch` and
  `fix/drop_cycle_classification_fix.patch`, found them equal, and
  removed the three worktrees. The three probe folders were deleted by
  path. The logs of the runs on the real tree went with them, and their
  figures are in sections 11 and 16. The peer's scratch stays.
- The inspector's share is filed as the first bullet of
  `RedstoneInspector.jl/design/pending.md`'s work order, "The core's
  format 2.0, at the next pin bump", committed there as `f52bba2` and not
  pushed. The coordinator read `RedstoneInspector.jl/AGENTS.md` and
  checked section 5's list against that tree: every file it names exists,
  and four fixtures carry a cycle, `failure_dead.json`,
  `failure_cycle.json`, `failure_nested.json` and
  `failure_user_types.json`. The page refuses an unknown major through
  `MAJOR` in `frontend/src/lib/loader.ts`. The list stays unbuilt.

## 19. The user's rulings after the close, 2026-12-02

The user returned to section 17's questions after the push. Each ruling
below is the user's, with its reason.

1. **The message reads, whole: "algebraic loop among `a`, `b`: a/y →
   b/u, b/y → a/u. Break it with a state, a `y_state` port, or a
   `UnitDelay`, which makes the signal discrete, sampled every base tick
   and held in between (§5.5). If a member's output on the loop does not
   depend on its input on the loop, split or refactor that member
   (§5.4)".** It replaces readings 1 and 11. The user found "contract"
   likely to puzzle an author new to the framework, and a clause naming
   the fallback's move too specific. "Output on the loop does not depend
   on its input on the loop" is the hop test in plain words. Like every
   message it starts in lowercase and ends without a period.
2. **`engage.md`'s paragraph follows the message**: "The last two, a
   split or a refactoring, serve a member whose output on the loop does
   not depend on its input on the loop. Each controller here is one,
   since it reads `v` only when it updates its integral term. But both
   remedies change the controller's code, and `DiscretePID` is the
   library's."
3. **`_probe_direct!` folds into `probe_stage2`'s loop**, which reuses its
   `in_values` for the input tuple. It landed as `4aa28198`, the gate at
   11225 of 11225.
4. **The root `Manifest.toml` is deleted and resolved again.** `Random`
   left Redstone's dependencies there. The fresh resolve moved 44
   packages, among them ForwardDiff 1.5, JSON 1.13, MatrixEquations 3.0
   and MatrixPencils 2.0, and the gate, the examples and the whole site's
   docs build stayed green.
5. **A split of the tracking controllers is an open question**, filed as
   the unordered item "A tracking controller in its own standby loop" of
   `../../pending.md`, as `6499639b`. An assembly is a plain struct with
   component fields (§8.4, D-039), so a split keeps `DiscretePID`'s type.

**§5.4's fallback archetype, the coordinator's reading.** Section 17
asked whether an input a neighbor consumes only in a fallback branch fits
the hop test. It does, once the dead hop is placed right. In D-140's
landing gear the strut computes `ψ_v` from the contact velocity, which
does not depend on `ψ_sw`, and the steering returns
`ψ_sw = engaged ? ψ_cmd : ψ_v`. The steering's hop holds, since its
castoring branch routes `ψ_v`. The strut's hop is dead, so the loop is
artificial. The split lands on the strut, and the contract's rung narrows
the steering, whose branch moves into the strut. So §5.4 needs no change.
The same placement shows that reading 1's "that member's contract" was
wrong and ruling 2's "the neighbor's contract" right, which ruling 1 here
makes moot. The user confirmed the reading, so §5.4 stands as written
and no item of `../../pending.md` keeps the question.
