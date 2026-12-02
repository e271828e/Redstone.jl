# Cold review notes: drop cycle classification (c43bef0a)

Worktree: ../drop_cycle_classification_review (detached c43bef0a). Julia 1.13.3 (juliaup default 1.13).
## Milestone 0: read notes record
- Gate launched in background at start -> probes/gate.log (julia +1.13, code_rules gate flags).
- Candidate F: message says "if a member's stage 2 does not use its input on the loop"; spec 13.8/D-493 say "does not route the looped input"; §5.4 hop = routes face to *port*. "use" misses split case (stage 2 uses input for another output). Need probe.
- Candidate F (low): _probe_direct! factored in ba0e17b6 "so the cycle classifier can run the same chain" -> now single caller, served tracer alone (record §14 saw and left).
- Candidate F: test/test_descriptor.jl:691 testset name "... at version one (§13.9, D-437)" asserts 2.0 at :694 -> untrue name.
- Candidate F (low): test/fixtures.jl:1044-1046 heading "the algebraic-cycle coverage set ... two gains whose declarations hold at Float64 alone": PinnedGain/TypedGain no longer in any cycle test (show, descriptor, linearize, Dual sweep only).
- Checked: no tracer names in src/test/examples/docs/src/README (rg sweep); Random gone, no users; _framework_synthesis still used build.jl:449; library docstrings' read claims match y_direct bodies (PID, DiscretePID, LQR, DLQR).
- F1 CONFIRMED (probe_split_case.jl): TwoWay y_direct (p=2a, q=3b), loop c/p->g/e, g/out->c/b. Message condition "stage 2 does not use its input on the loop" false for c (q reads b) and g, yet hop b->p dead: §5.4's split case. Spec §13.8 says "does not route the looped input"; D-493 "does not route the looped input". Same wording in engage.md:174-176.
- Battery (linkify no-op, check_refs, check_rows, check_glossary --strict, check_bold): clean, tree clean. probes/battery.log
- Low: pending.md:19-21 bullet still says "the code commit and its cold review are next" after c43bef0a (stage not advanced by the code commit).
- Checked sound: §13.9/App C/schema vs _cycle; format 2.0 at all sites (descriptor.jl:10, json FormatVersion const 2, desc text, tests 358/694); companions six; code_map; rules diffs; T=ForwardDiff.Dual{TrimTag,Float64,N} real at trim.jl:651; engage paragraph links (DiscretePID linked at :34), cascade uses DiscretePID tracking with δe_track=>q_ctl/v.
- Mutant harness: probes/mutant.py + run_mutant.sh (revert by git checkout -- src). Planned: hop_eval, format1, nothrow, tarjan_cross, one_cluster, frame_interrupt, no_ladder. probe_scc.jl for tarjan_cross.
- Waiting on gate (bjmrxg8h2).
- F1 nuance: "does not use the input on the loop" is ruling 2's proposed text (notes §2.2); spec §13.8 (same amendment) says "does not route the looped input". Report as untrue sentence + question for user.
- GATE: 11219/11219 pass, exit 0, 10m24s (julia +1.13.3, code_rules gate flags). probes/gate.log
- MUTANT hop_eval (drops edge when y_direct at u=0 vs face=1 unchanged; Float64 faces, u-only bundles): RED, 2 failed+1 errored in build (tangle :200/:201, DerivativeFed testset :205). log mutant_hop_eval.log
- MUTANTS (routed files, each alone, reverted, tree clean):
  format1 descriptor: RED 79 failed (schema const + == at :358,:694,:639).
  nothrow build library diagnostics descriptor: RED 1F+30E (build 145,176-181,1695...; library 45 sites incl isa-only ones).
  tarjan_cross (elseif on_stack -> else) build library diagnostics descriptor: SURVIVED (436/436 build, 3541 library...). probe_scc.jl under mutant: 1 diagnostic [x,y], cluster p,q LOST (base: 2). Missing test; pre-existing (no removed testset had two clusters joined by a one-way wire).
  one_cluster (for scc in [nodes]): RED (build 176-181, library 3505).
  frame_interrupt (_passes_frame drops InterruptException): RED test_build:1121 ("a carrier and an interrupt pass through the frame unwrapped") + :2124 sweep. So nominal probe interrupt handling pinned outside the tracer.
  no_ladder diagnostics: RED test_diagnostics:1435.
- EXAMPLES: julia +1.13 --project=examples Pkg.test(): Longitudinal 339/339, exit 0 (instantiate examples/test first). README probe probe_readme.jl: printed block MATCHES run.
- DOCS: julia +1.13 --project=docs docs/make.jl (after instantiate): exit 0, only deploy-detect warning. engage page prints two cycles in new wording (page_outputs.jl lines 79-81). Stale copied Manifest lists Random in Redstone deps -> 'deps changed since manifest resolved' warning (local, untracked).
- PKG.TEST: julia +1.13 --project=. Pkg.test(): 11219/11219 exit 0. tarjan_cross on examples longitudinal: SURVIVED 339/339. tree clean.
- docstring_roster (--project=test): all checks empty. Writing report next.
## Delta check e546b4b8 (on c43bef0a), 7 files +31/-10
- F1 fixed: message, == pin, README:115, engage.md all say "does not route its input on the loop to its output on the loop". Old clause restored alone in src/diagnostics.jl -> diagnostics RED 1 failed at test_diagnostics.jl:1435 (delta_f1.log). probe_split_case.jl: c now meets the condition (b not routed to p) -> truthful. probe_readme.jl: README block MATCHES run.
- F2 fixed: new testset test_build.jl:184-199 (Sum/Gain, 6 asserts). tarjan_cross alone -> build RED 1F+2E (:194 length 1==2, :197, :198) (delta_f2.log).
- F3 fixed (name "at version two"). F5 fixed (DerivativeFed heading; gains under own heading "(§8.2, §9.4)"). F4 not applied (to user). F6 coordinator's.
- Nothing new wrong. Tree clean at e546b4b8. Sign off on c43bef0a..e546b4b8.
