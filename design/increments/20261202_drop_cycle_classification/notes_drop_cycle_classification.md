# Notes: drop the cycle classification

The increment that removes the feedthrough tracer and the verdict it gave
a refused cycle. The build still finds the cycle, names its cluster and
refuses the tree. The item is the bullet "Drop the cycle classification"
of `../../pending.md`, and the decision is D-493. This file holds the
user's rulings with their reasons, what the amendment changed, what the
code and the records still owe, and the inspector's share. When the
prototype settles it becomes the increment's record.

## 1. The state on 2026-12-02

- The amendment is landed with this file: §5.4, §5.5, §7.2, §9.4, §10.2,
  §13.8, §13.9, Appendix C and the glossary in `../../spec.md`, D-493 with
  the supersessions and the annotations in `../../log.md`, and
  `../../pending.md`.
- No file under `src/`, `test/`, `docs/` or `examples/` has moved. The
  code still classifies, and its format is still 1.0.
- Next: the prototype, by a high-tier agent in a scratch worktree under
  `../Redstone.jl-worktrees/`, then the readings round.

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
