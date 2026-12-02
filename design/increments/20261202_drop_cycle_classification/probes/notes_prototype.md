# Prototype notes: drop the cycle classification (D-493)

Worktree: /Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification, detached at 977c054b.
Probes: this folder.

## Milestone 0 (start)
- Read AGENTS.md, notes (sec 2,4,6), D-493, spec 13.8/13.9/5.4/5.5/App C, code_rules, code_map, docstring_rules.

## Milestone 1: src edits (done)
- src/tracer.jl deleted (plain delete, unstaged, so `git diff` shows it).
- src/Redstone.jl: include and `using Random` gone; Project.toml: Random gone (test/, examples/, docs/ use no Random: rg found none).
- src/build.jl: `_cycle_diagnostics(structure, edges, remaining)`; `_outputs` loses `mstores` (only fed the tracer); `_probe_direct!` docstring loses the classifier.
- src/diagnostics.jl: AlgebraicCycle = members, wires; `_hop`, `_modes`, `_cycle_hint`, `_BREAK_CYCLE` gone; message one sentence.
- src/descriptor.jl: `_cycle` members+wires; DESCRIPTOR_FORMAT 2.0. descriptor.json: Version 2.0, major const 2, Cycle members+wires, DeadHop/TracedMember gone, header sentence on 1.0 rewritten.
- src/library.jl: four docstrings + two comments (DiscretePID, DiscreteLQRTracker "traced from its structure" sentence deleted as false).
- src/declare.jl: invoke_declaration docstring drops `_trace_direct`.
- Other src hits judged: classify/classify_tier/classify_bundle_field, "deadline", "deadband", "untraced" (trace=false), leaves.jl:14 (Julia's classification), model.jl:1287 (bundle law) -- all other mechanisms.
- Base gate running in exported tree probes/base (git archive 977c054b) -> probes/gate_base.log, for per-file totals.

## Readings taken so far
- Message wording: "...(§5.5); if a member's stage 2 does not use its input on the loop, narrow that member's contract or split it (§5.4)". Changed "the neighbor's contract ... that member" of ruling 2 to "that member's contract ... split it": in §5.4 the "neighbor" that consumes an input only in a fallback is the member whose hop is dead, so the contract narrowed is that member's.

## Milestone 2: tests, docs, design edits (done, untested)
- test_build: kept naming testsets (D-245 -> D-012 in the tangle's title); dropped 21 verdict/tracer testsets; added two trimmed: DerivativeFed loop through `b` refused w/ members, wires and `fieldnames(AlgebraicCycle) == (:members, :wires)`; DiscreteMap cycle refused w/ members, wires. Bare-port loop retitled "named", BareMute fixture gone.
- fixtures.jl: removed FlagPick ModePick GearPick PhasePick SampledPick FlaggedGain Solo SoloPick AllFlagsPick Command CommandTuple CommandPick CommandPacker StructuredFed StructuredPacker packed MisprobedCommand ThrowingArm InterruptingArm InvariantArm Latched Piecewise (22 names; 18 AbstractComponent types). Kept DerivativeFed (tangle), PinnedGain, TypedGain (DUAL_PINNED, carrier test). PinnedGain docstring trimmed.
- imports.jl: Tracer, Undecidable gone.
- test_descriptor: format 2.0 x2; cycle `keys == (:members, :wires)`; artificial/TypedGain/unclassified parts gone.
- test_diagnostics: two classified occurrences gone; "does not route" occursin gone; rendering: one `==` on the whole message.
- test_library: verdict asserts trimmed; Switch/Select not-picked testsets kept w/ members+wires; PID/LQR testsets retitled.
- examples/test/test_longitudinal.jl: ch.6 all-isa; ch.9 retitled, verdict lines gone.
- README sample message replaced (to verify with probes/readme_probe.jl).
- code_map: Redstone.jl include list, `_probe_direct!` bullet, tracer.jl entry gone, D-493 on descriptor.jl and diagnostics.jl Spec lines.
- code_rules: discrete-cluster caveat deleted (previous bullet's `;` -> `.`); routing row loses `tracer`; naming example `T = Tracer{true}` -> `T = ForwardDiff.Dual{TrimTag,Float64,N}` (trim.jl:651).
- brief_rules: classification-claim sentence -> '"Closes a cycle as X does" is probed per port, by building the loop.'
- companions: pid_anti_windup, lqr_tracker, linear_systems, library_inventory, examples_inventory, longitudinal_aircraft.
- Left: engage.md prose (after seeing build), docs builds, battery, gate, Pkg.test, examples, mutants.

## Milestone 3: routed subset green
- `JULIA_LOAD_PATH="@" julia -t auto ... --project=test test/runtests.jl declare assembly build diagnostics leaves show descriptor library` -> selected 6880/6880 (probes/subset1.log). Per file: declare 64, assembly 398, build 436, diagnostics 1115, leaves 165, show 236, descriptor 925, library 3541.
- Dual sweep after: 144 covered, 63 skipped, 111 refused at nominal.
- engage.md prose drafted; docs engage build running -> probes/docs_engage.log

## Milestone 4: README, engage page, battery
- README message verified live: `julia --project=. probes/readme_probe.jl` prints the new message exactly as README now has it.
- `julia --project=docs docs/make.jl engage` exit 0 (only cross-page @ref warnings of a one-page build); `julia design/tools/page_outputs.jl docs/build_pages/tutorial/engage.html` block 5 prints two AlgebraicCycle messages (V_ctl/select_δt, q_ctl/select_δe) in the new wording.
- engage.md prose: "Each diagnostic names a loop's members and its wires, then the ways to break it. The first three put a state on the loop. The last two, a narrower contract or a split, serve a member whose `y_direct` does not use the input on the loop. Each controller here is one, since it reads `v` only when it updates its integral term, but both remedies change its code, and `DiscretePID` is the library's."
- Battery from design/: linkify (no-op, no diff), check_refs OK, check_rows OK, check_glossary --strict OK, check_bold OK. Logs probes/battery_*.log.
- Full docs build running -> probes/docs_full.log. Base gate still running -> probes/gate_base.log.
- Full docs build `julia --project=docs docs/make.jl` exit 0, only the deploy-skip warning (probes/docs_full.log).
- Examples: `julia --project=examples -e 'using Pkg; Pkg.test()'` 339/339 (probes/examples.log); base tree 340/340 (probes/examples_base.log). -1 = ch.9's `isempty(cycle.dead)`.

## Milestone 5: base gate figures (probes/gate_base.log, exported tree at 977c054b)
- Base gate 11385/11385 (confirms peer's figure). Base per file that move: build 561, library 3555, diagnostics 1131, descriptor 936. Base Dual sweep: 156 covered, 63 skipped, 113 refused at nominal.
- Accounting (expected new total 11219):
  - build -125: 21 dropped testsets = -131 (every-hop 5, artificial 4, dead chord 3, prefix 3, Bool/enum 8, struct Bool 2, solo enum 2, Symbol 4, structured 6, 65536 4, discrete 2, pinned 2, no-walking-leaf 2, trace throws 10, interrupt 2, sampled 12, unions 5, unary/norms 10, decisions 39, Float64 3, identities 3); +7 added (DerivativeFed refusal 4, DiscreteMap refusal 3); bare-port loop -1.
  - library -14: Select 3 starts x -1; PID clamp -1; scheduled Kp -1, Ki -1; discrete PID clamp -1; standby -2; tracker z_ref 2 tiers x -1, LQR v -1, discrete v -1; cascade -1. Switch unchanged (2 asserts x 4 iterations either way).
  - diagnostics -16: two classified occurrences x 3 asserts = -6; spot occursin -1; rendering 10 -> 1 = -9.
  - descriptor -11: real-loop verdict 2 -> keys 1 = -1; artificial 3 + round_trip 2; TypedGain 2; unclassified 1 + round_trip 2 = -10.
- Dual sweep moved: covered 156 -> 144 (-12), refused 113 -> 111 (-2: CommandPick MissingProbeValue, PhasePick Symbol root input), skipped 63 unchanged (the four removed parametric fixtures are UnionAlls the sweep never saw). Pinned skipped count 63 and floor >= 90 hold; DUAL_PINNED unchanged (TypedGain kept).
- Gate on worktree running -> probes/gate.log.

## Milestone 6: gate green
- Gate (code_rules flags, full suite) on worktree: Redstone 11219/11219, exit 0 (probes/gate.log). Per-file differences vs base exactly build 561->436, library 3555->3541, diagnostics 1131->1115, descriptor 936->925; every other file equal (probes/base_files.txt, new_files.txt). Sweep 144/63/111.
- Next: Pkg.test() (running -> probes/pkgtest.log), then mutants (probes/mutant.py).
- Pkg.test(): 11219/11219, 'Testing Redstone tests passed' (probes/pkgtest.log). Mutants running via probes/run_mutants.sh.

## Milestone 7: mutants (probes/run_mutants.sh, mutant.py; logs mutant_*.log), all reverted, src diff unchanged after
- field (AlgebraicCycle gains `classification`): build 1 fail, test_build.jl:215 (fieldnames pin).
- discrete_edges (`_outputs` skips discrete consumers' edges): build red at :218 (DiscreteMap testset) and :2124 (sweep's NOMINAL_PASSTHROUGH/refusals move).
- selfloop (SCC filter drops the self-edge clause): build red at :184 (self-wire testset).
- nosort (`sort!(wires)` removed): build 8 fails (algebraic loop is a build error, each cluster, tangle, DerivativeFed, DiscreteMap, bare-port...), library 14 fails (Switch, Select, PID clamp, scheduled, discrete PID clamp, tracker, cascade).
- descriptor_key (`_cycle` adds classification): descriptor 4 fails (round_trip schema x3, keys pin :462).
- no_ladder (message loses the ladder clause): diagnostics 1 fail at :1435 (rendering ==).

## Milestone 8: coordinator's five points
1. engage.md: coordinator's paragraph pasted, rewrapped (76/69/76/78/78/54, page max 78). Rule check (roadmap_tutorial 521-647): rule 19 breaks, "contract" is a glossary term (g-contract) first mentioned on the page -> "a narrower [contract](@ref g-contract)". Rebuilt `docs/make.jl engage` exit 0; block 5 prints the same two messages (probes/engage_block5_v2.txt); g-contract anchor exists in the full build's glossary.html.
2. code_rules naming bullet: lines 196+197 hold 168 chars, more than two 80-col lines, so the changed line is split in two ("  and a binding that plays one's part" / "  (`T = ForwardDiff.Dual{TrimTag,Float64,N}`, a `Dual` width"); next line untouched. Widths 71 77 37 60 75. Battery rerun: all exit 0, linkify no-op (battery2_*.log).
3. fixtures.jl DerivativeFed: "is §5.4's last paragraph, artificial at port level" -> "is artificial by §5.4's test, the case of its last paragraph".
4. COV_EXCL_LINE: 61 marked lines in src. Bound: tracer.jl's calls into other files intersected with marked functions -> probe_value (lines 287, 311) only; plus the removed tests' paths (builds of removed fixtures, Tracer's Base methods, descriptor round trips) -> on the build path probe_value(Bool), nleaves(Real/Enum), default_name, severity(::Diagnostic), stop_reason(::Any), transparent_container(::Group). nleaves: test_leaves.jl:106 and :147 call directly. Others run in every build / kinds loop. probe_value(Bool): recording override probes/probe_bool_cov.jl -> build file: 30 hits, all in the Dual sweep; library run pending.
   probe_value(Bool) library run: 57 hits; deliberate surviving testsets reach it, among them "the switch publishes the selected input and linearizes to its selection (§13.7, §14.10, D-313)" (6), "the PID's four spellings linearize by the law and walk under `Dual`" (8), "the reset form linearizes as the plain one about a held `reset`" (2). No test added.
5. Points 1-4 changed src/ and test/ only in a docstring (fixtures.jl DerivativeFed), so no routed subset. `git status --short`: no untracked file, nothing staged; HEAD still 977c054b, no commit.
