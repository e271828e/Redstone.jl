# Campaign ledger (worktree Redstone.jl-worktrees/streamline, branch streamline, base 4d330e95)
Baseline gate: 13842 passed, 370 s. Bench baseline: bench/baseline.txt (pending).
User rulings: API changes OK (tutorial, inspector follow); friction list OK as source; priority streamline core > latency > loop > memory;
 no session constraints; one commit per proposal; no spec/log edits, list what they'd need; cold review of large ones; report at end; no push/merge.
## build layer (explorer done; probes in explore_build/)
B1 ties by component index in `_outputs` build.jl:186 (Kahn w/ successor lists): chunk types 17->2 on 64 repeated units. ~0 lines. first.
B4 one `_check_store` for _check_state_write 1055,_check_derivative 1426,_check_update 1462, handler m 1150. -80. positional args, unspecialised.
B2 wiring resolved once: draft.feeds consumer=>producer one-level index; terminal_producer follows dict. -85. contradicts D-315, D-261. TwoProducers names wired hop.
B3 Declared record per ComponentEntry, read once (now ~11x). -60. D-261 friendly. constructors unspecialised, fields Any.
B5 walk pushes rows, drop StructureDraft columns. -35.   (B2,B3,B5 one agent: all edit _walk!)
B6 2 expr builders for 4 in leaves.jl. -30, emitted code identical.
B7 trial binding attribution shrink -40 (D-465) owner's taste.
Defects: handler bare mode message stutters; ConformanceFailure prints empty path at primitive root.
## diagnostics layer (explorer done; probes in explore_diagnostics/, bindings_proto.jl, p2,p3,p5,p6)
D1 ArgumentInvalid/BindingContractMismatch/DeviceContractMismatch/ReadSetMisuse/ConditionNodeMisuse/DeploymentInvalid: text built at the check (field `text`), reason a tag. -130..170. @noinline refuse helpers. Tests stay on call/reason/argument/value; keep `related`. NOT for ReadResolution, ConditionResolution, ConformanceFailure, IllegalPortType, runtime kinds.
D2 one `_assert_lifecycle(sim, op, legal)` for 6 spellings; fold MissingInit into ServiceLifecycle(:built) (reverses D-108). -45. ~13 tests.
D3 = B4 but leave handler m branch alone. Identical messages probed.
D4 `abstract type Warning <: Diagnostic`; path by hasfield. -60. AlgebraicCycle, PathResolution keep methods.
D5 KindCounts as NTuple indexed by kind type in KINDS. -32. totals[MalformedDatum]. 11 test files. check WriterRow isbits.
D6 at_component rebuild gone (COMPONENT_PATH read by raisers); CheckpointMismatch what=:port/:scope + one compare helper; AlgebraicCycle.wires tuples. -35
D7 refuse(d)/refuse_any(diags) one throw door. do with D1.
D8 drop unreachable _replay_writer refusal, ReplayUnknownFace Symbol arm. -12
Defects: 16 messages print `` for a root primitive (use _at_path); PathResolution.path is spelling, not declaring level; checkpoint/overlay! on :built don't mention init!.
Order: 3,4,6,8; 2,5; 1+7.
## periphery layer (explorer done; probes in explore_periphery/: stagep.jl, ring.jl, real_log.jl)
P1 staging: Staged{values::Vector{Any} of RefValue{Ti}, touched::Vector{Bool}}, Writer untyped, pending/taken swap under the word; deletes Batch, StagingCell, raw pointers, 3 generated fns, drain/replay thunks, _precompile_feed. -90. amends D-202,D-544,D-545. port object must hold the table (boxing). No safepoint in busy span. NEEDS ns measurement of drain/stage.
P2 log as arithmetic ring: slot = mod(q, M+1)+2, thinning doubles; M even (odd log_max rounds down). -60. probed equal. self-contained.
P3 one writer record + plane.writers list [devices..., harness, loop]; drops WriterAccount, ResidueRecord, run_tasks, roster threading. -50. With P1.
P4 door skeleton `_open!(sim, op, rec) do hooks`, `_recording(...)` one home of 5 kwargs, _assert_lifecycle (=D2). -80. Traps: log_signals must hit @nospecialize; unknown kw MethodError.
P5 replay! only opens; run!/step! advance; `from=` replaces restore=false; step!(t_to=). -40. OWNER TASTE. loses paced replay w/ devices halting midway.
P6 one advance body + one tail. -60. RISKIEST, last and alone. interrupt tests gate.
P7 = D5 but NamedTuple counts + getproperty keeps names (prefer this).
P8 drop 6 test-only forwards apply!, evaluate!, boundary!, offtick_boundary!, boundary_zero!, integrate!. -6
Order 2, 1+3, 4, 5?, 7, 8, 6.
## library + user view (explorer done; prototypes in explore_library/)
L1 controllers: saturation=0, engaged=true, v=nothing as ordinary value-or-AsPort kwargs; removes hold, tracking, Hold, Track, axis_ports. 206->172 lines; aircraft loses `free` constants. bit-identical probed. low risk. D-385, D-324 respected mostly.
L2 one `wires` list instead of input_/local_/output_wires: no-slash endpoint = face; tuple fan-out anywhere; refuse input face sharing a child's name. core -40..60; examples -20%. 667 test lines + 103 docs. OWNER TASTE. touches _walk! (after B2/B3/B5). LAST, separate commit(s).
L3 channel_events: guards/handlers once for scalar+vector; AbstractHysteresis for Relay/Comparator. 211->106. bit-identical probed.
L4 selectors over several names get_state("", (:V,:γ)); trim! baseline=set() default (F3); compact show for Group, Model, Checkpoint, Trace (F24,F25,F46).
L5 Discretized(StateSpace(...)) wrapper replaces 2 types. -15. by reading only.
Audit: F8 stale (Matrix gains accepted already): drop SMatrix conversions in examples lqr_gains; F9 map(Relative, sensor_multipliers) works; F29,F37 cheap.
Defect L-d1: malformed wire endpoint -> raw MethodError; fix in _check_wire_shape (structure.jl:609).
## execution layer (explorer done; probes in explore_execution/: frame_probe, stepper_probe, walk_probe5, fp_probe)
X1 t* is a step that ends early: one loop, _localize! query. -65. 108 runs bit-identical probed. cursor.index=1 before arrival rhs; integrate! leaves fresh false. low risk.
X5 tick Int with OFF_TICK/ESTABLISH constants; ~1000 LLVM lines of event_phase! gone. -20. likely best first-run saving. low risk.
X3 one RKStepper over Tableau{S}, control nothing|StepController. -60. bits identical probed; SPEED unmeasured on wide state. DP5 cheap after. contradicts DP5 notes R3.
X6 drop Fingerprint; compare builds' activations at restore. -25.
X2 one type-level conformance check shared by probe and generators (= B4 = D3, superset). -160 guess. generator helper @nospecialize + for loop.
X4 one Entry, one Chunk, one walk; -130. HOT PATH. traps: Chunk.entries not const; op needs where{OP}. after X5.
Floor start: separate commit, changes BS3 trajectories, needs user ruling. offer only.
Order X1,X5,X3,X6,X2,X4.
## services layer (explorer done; working prototype of S1-S3 in explore_services/proto, hashes equal)
S1 drop SpecializedPlan/compile_plan/Authored/XWrite.../ConditionShapeDrift; condition nodes untyped; trim resolves each eval (+ establish_defaults! + assert_total each eval). -170. reverses D-066, D-423.
S2 one ServiceTag Dual width 8 for trim+linearize; drop `width` kw. -25. extends D-272
S3 TrimProblem untyped fields; _established + _lifted helpers shared by trim/linearize. -30.
 S1-3 together: first trim 2.5s->1.5s; new baseline shape 640->30ms; linearize after trim 450->215; warm trim 0.22->0.51 ms, 10-dec 0.70->2.3 ms.
S4 one ReadSelector struct (kind), Reads plain data, typed Reader only for bindings. -80. wide test churn.
S5 signal through resolver. -30.
S6 cheap: F3 baseline default, F22 Series ==, F19 show n of m, F21 series(t), F25/27/24/46 show, F51, F52, String->AbstractString paths.
# TRACKS (one worktree each, branch off streamline; I integrate)
T1 build: B1, L-d1, X2=B4=D3, B2, B3+B5, B6 | T2 exec: X1,X5,X3,X6,X4 | T3 services: S1-3,S5,S4,S6+L4 | T4 periphery: D2+P4,P2,P7,P8,P1+P3 | T5 library: L3,L1,L5,F8
Wave 2: T6 diagnostics D4,D6,D8,defects,D1+D7. perf fixes from the measurer. Wave 3: P6 tail, L2 wires, P5 replay. Then cold review, gate, bench, docs build, report.
## Measurement (done). Harness bench/: run.py <tree> <out> [n] [scen]; compare.py; ladder.sh interleaved (use this for comparisons). baseline.txt
Baseline first-run totals cold s: small 2.86 aircraft 4.71 repeated 3.30 distinct 6.27 service 3.48; topology change 0.77/1.85/0.70/2.25
patches/: barrier(0 lines; invokelatest in invoke_declaration, _declared_workspace, 4 device sites; fixes real invalidation defect: user's first stop_reason/ws_init/x_projection method drops package code; test_precompile misses it)
 exec (+16: chunks in Vector{Any}, one dynamic call per chunk; table always has Float64,Bool,Int64,Int8,Int32 blocks; enum stored as integer) nospec(+56; @nospecialize over type walks; jl_new_structv ccall = internal, weigh)
 combo2 = those+typed collections; combo3 = +trim width 8 (=S2); combo4 = +2nd workload.
 combo3: small 0.72 aircraft 1.03 repeated 1.27 distinct 4.28 service 0.74; topo 0.21/0.18/0.09/1.61. loop +2..7%, warm trim +24%, warm build +15-19% on synthetic. hashes same. NO tests run on it.
 Not done: warm build/loop profile (bench/profile.jl <scen> <build|loop|bs3>).
PLAN: exec track does erased chunks as X4b. After integration, track T7 latency: barrier, nospec (look for run-once vector form instead of NamedTuple reflection), workload, test_precompile fixtures.
## DONE services (10 commits d6fd0bc8..4803301e on streamline-services; suite 13758/13758; src 12304->12005)
first trim 3.2->1.4s(3 dec) 3.6->1.1(10); new baseline .8s->5ms; linearize after .6->.13; aircraft trim ~3->1.8, lin .77->.18; WARM trim .23->.29ms, .72->1.02ms(10), aircraft .168->.207
API: ConditionShapeDrift gone; ConditionNode abstract; ServiceDual replaces LinearizeDual, linearize `width` gone; Get* 5 types -> ReadSelector; signal takes leaf steps + AbstractString (warm 3us vs .1-.7); trim! baseline=set() default; get_state("",(:V,:γ)); Series ==, hash, call at t; compact shows; report says solver.
Spec/log stale: D-066,D-423 reversed; D-272,D-072,D-276,D-407,D-440,D-511,D-474,D-476 amended; D-488 part reversed; §14.2-14.4,14.8,14.10,11.2, App B,C, glossary "value read".
Assertions removed: zero-alloc of condition trees/specialised apply!/trim eval/_seeded/executor reads; shape drift; width refusal; signal-never-parses inverted.
Rebase notes: sim.jl _check_recording/_selected_ranges take entries as vector; overlay! base=_held_stores; build.jl Layout loses bare_outputs, component_paths; refuse_path gone; leaves _accepts unspecialised; checkpoint _restore_stores! inlined.
Unverified: docs build, doctests; S3,S5,S6 not tested alone; inspector only grepped.
## DONE library (5 commits bce3fde0..f91a5258; suite 14148/14148 (new exhaustive rows), examples 344/344, docs build+doctests ok; src 12304->12159)
L3 events once (scalar compile +3-7% noise, vector -17..28%); L1 value-or-port controllers, hold/tracking removed, aircraft bit-identical in every mode; L5 Discretized wrapper; F8; F9.
Notes: ContinuousLQRTracker at a Dual with K_int port: one partial's last digit differs (fma guess). Non-localized Comparator at Dual at exactly prevfloat(lower): unreachable.
Assertions: 3 TypeError on hold=1.. replaced by InexactError x2 + DimensionMismatch. stale: D-385 form, D-383, companions pid_anti_windup, lqr_tracker, linear_systems, library_inventory, limited_integrator_variants; docstring_rules rule 11; INSPECTOR scripts/synthetic.jl lines 11,244 use Discretized* types. descriptor lists fixed.saturation/engaged/v first.
## DONE periphery (6 commits e7f8b912..6fa8261c; src 12304->11901). FULL SUITE NOT GREEN AT RUN (4 test faults since fixed, files rerun green; no full rerun)
P2 ring (odd log_max keeps one fewer; log_max=1 only ends); P7 KindCounts NamedTuple alias; P8; P4 gate/_open!/Recording, MissingInit gone, restore! 3->1, trace header own checkpoint; P13a staging (stage! 52->19ns/1 face; drain 10 touched +70ns, 40 touched +.3us, 300 +2-3us; init! w/ 300-face device 1.55->.47 s; construction +40ms); P13b writers list (residue holds WriterStatus: .writer->.who).
Stale: D-137,D-530,D-108 rev,D-219,D-274,D-202,D-543-545,D-203,D-193; §9.8,11.1,11.2,11.4,11.8,12.6,12.7,13.5,App C; code_rules names _record_size,_store_entries!,_apply!.
Cold review first: word protocol _take_batch!/_merge_batch!; trace header. test_trace restore! door test compares state.layout: remove with X6. ReplayUnknownFace Symbol arm unreachable (D8).
## DONE build (7 commits, tip 1040f8e7, suite 13854/13854, examples 344; src 12304->11904)
10-aircraft warm build 101->39 ms (Dual 117->44), Simulation 13.3->3.1 ms, allocs 1.75M->0.33M. Structure gains feeds, component_index, level_index; IllegalWireEntry :malformed; TwoProducers names wired face once; declarations read once (ComponentEntry.declared). _mismatches shared.
Stale: D-315, D-261, D-236, §9.1 ~5274, ~5447, App C, §8.6/D-477, code_rules names flatten_tree!.
REMOVED TEST: SIGINT inside StepError build (LateSignal), 10 assertions: no user code runs there; mask itself now untested in that scenario -> cold review check.
Left: conditions.jl/readers.jl/linearize.jl rereads -> entry.declared (integrator told).
## INTEGRATED services+library+periphery+build at streamline 016cb6bf (29 commits): suite 14069/14069, examples 344, docs+doctests ok, src 11059.
Follow-ups: _copy_stores! (model) vs _restore_state! (checkpoint) duplicate -> exec integration; boundary!/integrate! on Model only tests call; comment_check: build.jl:64, library.jl:80, continuous.jl:114,331; code_rules stale names.
WAVE 2 from 016cb6bf: streamline-diag (T6), streamline-latency (T7), streamline-tail (P6). Then exec merge, then L2 wires, P5 replay (each separable), cold review, bench, report.
## DONE exec (6 commits 8f136cc0..d886dd88 on streamline-exec, suite 13845/13845; src 12304->12026)
X1,X5,X3 (RKStepper{A,T,S,C}; +-2%),X6 (ModelState.layout gone, public),X4a (untyped chunks; Executor{T,S}),X4b (common blocks+enum as int).
cold total small 3.11->2.31 aircraft 5.04->4.12 repeated 3.60->2.37 distinct 6.87->5.35; first run x.11-.34; loop RK4 x.82-1.00. EVENT models of trivially cheap components SLOWER: 16 comps x1.14 (+60ns/step), 80 comps x1.34 (+450ns/step): 11 ns per dynamic chunk call. warm Simulation +27% (.1-1.4ms). warm linearize read x1.13 uninvestigated.
Stale: D-461 "6 sweeps of 667", DP5 notes R5,R3, D-205, §12.6,§12.7,D-255,D-274, §9.7,D-086,D-288,D-289, D-162,D-518; companions frame_walkthrough, store_at_rest_walkthrough.
## DONE diag (9 commits 28f453c7..6eac475c on streamline-diag, base 016cb6bf; suite 14143/14143, examples 344; src 11074->10886)
D4 Warning supertype; defects root naming(19 kinds)+PathResolution path; D6; D8; D7 refuse/refuse_any; D1 six kinds carry text. 1213/1218 messages identical (5 embed MethodError candidates).
Exec merge: exec's _check_addresses! needs what=:port,name=last(key); schedule/scope calls need new `what` values; _compare! same helper.
Eager text: a user value's throwing `show` now replaces the refusal. Latency of eager text unmeasured. Stale: App C rows PathResolution, CheckpointMismatch, ReplayUnknownFace, six kinds; comment_check.jl:53 needs (Diagnostic|Warning).
Defects not fixed: trace first-page refusal blames the log ("log_max = true") in _reserve_trace; UnboundedRun prints {} at root; _named defined twice (roster, diagnostics) with unrelated meanings.
docs not built.
## INTEGRATED exec at streamline 50e27f87 (37 commits): suite 14083/14083, examples 344, docs ok, src 10779. Bitwise vs 4d330e95: 220 runs/7941 digests, 0 differ (track_integrate/bitcmp.jl, bitdiff.py, bits.sh).
Extra: f0126800 store helpers, 50e27f87 integrate! dropped. New enum root input test. `_stores` two meanings (assembly.jl vs readers.jl) -> rename.
NEXT integration: diag (then fix trace-reservation message, _stores, _named), latency, tail (if kept).
## DONE latency (5 commits c919b40d,137d96ed,75ef072d,11114f6e,e11d936e on streamline-latency; suite 14069/14069, examples 344; src 11059->11041)
Cold first-run s, interleaved, busy: [4d330e95|016cb6bf|tip|tip+exec|+entry patch] small 3.70|3.01|1.45|.51|.39 aircraft 6.14|3.63|1.78|.81|.76 repeated 4.50|3.51|2.36|.84|.92 distinct 8.42|6.68|5.17|3.58|2.26 service 4.27|2.13|1.83|.26|.30. topology: 1.00->.13 2.34->.04 .93->.04 2.58->1.10. warm build aircraft 8.6->.88ms small 2.3->.48 repeated 41->6.8.
Keyed record (names,values,bare) replaces declared_at/keyed_ins/keyed_outs/is_bare/store_fields...; Group loses 5 type params (descriptor signature string "Group" - CHECK INSPECTOR); local_wires evaluated first.
Integration: conflicts resolve w/ track_latency/resolve.py; after exec apply track_latency/0001-Build-an-entry-from-its-fields-without-a-constructor.patch (2 test failures there = old FreshBank fixture). e11d936e droppable alone.
T7c second workload: NOT worth it. Instead: _entry spells wires eagerly (repr 15-19 ms per tuple length) -> lazy; u_types(::Select)/controllers' filter 20-65 ms in library; Simulation kw sets 100-160 ms.
Stale: code_rules 51-56 (is_bare, keyed_ins), spec 4069, log 7699 (Group params), LevelEntry fields, D-437 keyed form.
## INTEGRATED diag + 3 fixes at streamline eb525346 (49 commits): suite 14158/14158, examples 344, docs ok, bitwise 7941 digests 0 differ, src 10611.
Integration tools in track_integrate/: freeze.sh names.sh undef.jl kw.jl gone.sh dead.py bits.sh cmp.py imports3.py tidy.sh. Mutants only in copies.
Integrator 2 takes latency (+entry patch, lazy _entry, library filters), later tail.
## INTEGRATED latency + 2a,2b,2c at streamline 7f19813c (57 commits): suite 14158/14158, examples 344, docs ok, bitwise 7941 digests 0 differ, src 10607.
cold totals eb525346->tip: small 1.81->.34 aircraft 2.53->.44 repeated 1.98->.69 service 1.28->.21 (distinct not run). warm build aircraft 3.28->.88. loop x.98-1.04. image 42.7->39.1MB.
INSPECTOR: julia suite 131/131; needs: 3 e2e tests (cursor.spec 127, detail.spec 60, 367) expect Group signature section; synthetic.jl 11,244 Discretized; already owed before us: fixtures.jl kinds model, unit tests on regenerated fixtures (format 5.0).
WAVE 3: streamline-wires (L2), streamline-replay (P5), both from 7f19813c, separable. Cold reviews R1 (build+exec+latency) R2 (periphery+services) R3 (library+diag+docs) of 4d330e95..7f19813c. tail pending.
## REVIEW r3 (library/diag/docs) TO FIX (scripts review_3/, m3.jl):
R3.1 PIDs accept nothing for any param; saturation=nothing gives wrong u silently (controllers.jl:103,130; c990f6d8): only :v may be nothing; test.
R3.2 nonlocalized Comparator threshold Inf fed Inf -> false (guard_form library.jl:92; 29522bbd): use u>=upper form.
R3.3 nested FaceNameCollision hides UnconnectedInput (aece4a49) (see also wires track)
R3.4 restore cell-size refusal lists zero blocks (checkpoint.jl:151)
R3.5 gather docs false claim (api.md:65, model.jl:1108); signal docstrings omit input faces
R3.6 Checkpoint print boundary is NEXT ordinal: say so or drop (show.jl:452, tutorial replay.md)
R3.7 small: Snapshot docstring dataplane.jl:469 `leaf`; README:33 hold; AbstractPID V; TrimReport "solver" vs backend docstring; event texts "the root component.snap"; unwrapped lines api.md, docstrings trim!, linearize, step!, run!, live!, gather, examples tracker.
DESIGN PASS owed before site rebuild: glossary App D (value read, signal, fingerprint), App B GetState.., MissingInit; companions pid_anti_windup §4,11, lqr_tracker 365,389, longitudinal_aircraft 318,437, library_inventory 329,452, linear_systems 374,390 (tutorial engage.md:40 links there).
## REVIEW r1 (build/exec) TO FIX (scripts review_r1/w: d17 d13 d3 d4 d6 d12; trees ../old ../new ../mut_b):
R1.1 LOOP SLOWDOWN: >4 distinct chunk types per walk -> dynamic call ~50ns (call-site cache is 4-way). us/frame old/new: 80 comps .79/1.35, 128 1.42/3.49, 300 3.61/12.87; one integrator 73->113ns. Fix: cap chunks per walk (cld(n,4)) and/or spread over several call sites.
R1.2 bare NamedTuple port accepts reordered fields, stores swapped (table.jl:80 _side_type; ec4e9a42). fix in mut_b; test.
R1.3 arrival derivative before theta=0 validation: run that passed now StepErrors (frame.jl:159; 5586a02e; spec 10.4 D-182 D-290). Revert order: validate first.
R1.4 handler returning non-NamedTuple at run time: opaque BoundsError -> refuse :return_type. R1.5 dead `fresh` writes model.jl:806 frame.jl:123. R1.6 snapshots copy empty common blocks (+240 B/boundary).
R1.7 intended changes to list: TwoProducers names face once; store diagnostics order; m_init/x_projection redefined after build need rebuild.
FIXER launched on streamline with r1+r3; r2 to follow.
## DONE replay (2 commits on streamline-replay base 7f19813c; suite 14125/14125, examples, docs ok)
fdd9afc1 step!(sim; t_to=) F18 (+9 lines; floors, while t_plus/t_end round up). affcc884 replay! only opens, 12->6 kwargs, `from=` replaces restore=false (-34); StepError.t_entry.
Lost: paced replay w/ devices halting midway staying initialized (t_to on run! would restore it). Against: replay-all is two calls; forgetting run! is silent. Stale: D-219,D-128,D-274,D-101,D-218(part), §12.7 + others. F18 in roadmap.
Rebase late onto streamline; owner decides each.
## REVIEW r2 (periphery/services) sent to FIXER: R2.1 run must own its writers (race attach! mid-run -> BoundsError; 3304af99); R2.2 plane reaches exec table: comment + code_rules exception (D-261) owner; R2.3 _report_violations/_report_trim! = refuse_any; R2.4 LogMemory docstring.
No finding: staging protocol (LLVM, ARM, stress), log ring, traces, trim, linearize, signal; 7/7 mutants killed.
## DONE wires (1 commit cd0f7b28 on streamline-wires base 7f19813c; suite 14145/14145, examples 345, docs ok) OWNER CHOICE
-31 src lines, examples -8/-9%. COST: 2 silent mistakes (dropped child/ where name is already an input face; two input entries with one name merge) refused today. Remedy: input face once as source w/ tuple (brings F5 back). Descriptor 6.0; inspector needs work. Stale: D-170 rev, D-041, D-314, D-303, D-210, D-477, D-473, D-437, D-246, D-279, D-315; most of 8.6 etc.
Coordinator's view: readability gain real, but it trades a build check for it; do NOT merge into main line; recommend against as is.
## DONE tail (2 commits 3cbac1f3, 9cad9afd on streamline-tail base 016cb6bf; suite 14115/14115; src -97; 0 alloc step, 381 vs 388 ns)
One body, one tail; closes base windows: SIGINT sweep 40/stmt: base stuck running 40/6120, device leaked unnamed 160, timeouts 76/76; new 0. No API change.
RISK: two signals a few statements apart kill/hang process 1-2% vs .2-1% base (Julia safepoint bus errors; hang cause unknown). macOS only. 9cad9afd redundant, droppable.
Open: unblock!s skipped after interrupt in tail (12.4 ruling?). Pre-existing: interrupt in init bracket's _shutdown! before hook skips release.
Differences: logging backend that throws in tail propagates raw.
NEXT after fixer: integrator takes tail onto streamline; rebase replay onto it. wires stays separate.
## FIXER DONE: streamline df3e83b1 (75 commits; suite 14202/14202, examples 344, docs ok, bits 7941/0 differ; src 10620)
R1.1 fix = 32 call sites per walk. Ratio to original, model alone: d1 1.93(+60ns) d16 1.48 d32 1.56 d64 1.21 d80 1.24 d128 1.05 d200 1.00 d300 1.15; events ev1 1.87 ev20 1.52 ev40 1.50 ev100 1.54 at chunk 16; chunk_size=64: d64+ .7-.9, ev20+ 1.00-1.09. One integrator via Simulation 253->304ns. Bench scen loops: small .86 aircraft 1.04 repeated .80 distinct .85-.93.
First run s orig/tip: small 3.24/.33 aircraft 5.18/.44 repeated 3.71/.67 distinct 7.16/2.13 service 3.94/.20; warm trim aircraft 1.07x
R2.1: gate rechecked under roster lock, _open! holds it (cost: finalizers wait; component waiting in init! on another task that stages would deadlock).
Not fixed (pre-existing): handler's return w/ undeclared key ignored silently at run time.
Hung procs: 2 leftover julia of tracks library/build, SIGTERM during compile -> atexit compile deadlock; killed; test in hang/try.sh.
FINAL MERGE: resume integrator 2: tail onto streamline; rebase onto master; replay rebased on top as own branch.
## HANG FIX (found via two stuck shells): Base.show(::IO, ::Type{Marker}) invalidated ~3.7k log entries at load incl. 2 Julia exit hooks -> SIGTERM during compile hangs: Redstone 24/32 (orig), tip 13/14, plain 0/32, fixed 0/28. PRE-EXISTING. patch hang/fix.patch, test in test_precompile red/green verified. Given to integrator 2 to commit.
## INTEGRATED ALL: streamline ea63d78c = 77 commits on master ba843625; suite 14239/14239, examples 344, docs+doctests, bits 7941/0; src 10524 (base 12304). streamline-replay-final dbff7b95 (+2; 14206, src 10501). streamline-wires cd0f7b28 on old base.
SIGINT sweep merged: 19000 trials no bad outcome (devices, devfail, fail, stepfail); double-signal risk stands. 9cad9afd dropped.
NEXT: final_bench.sh (track_latency/bench, ~15 min, needs quiet; asked user), then the report design/reports/20261223_streamline? + summary.
