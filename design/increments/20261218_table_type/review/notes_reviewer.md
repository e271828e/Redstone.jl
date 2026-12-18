# Cold reviewer's notes, table type increment

## Milestone 1: reading done (2026-12-18)
- Read prompt, code_rules, increment_rules stage 5, notes_table_type, roadmap section, D-537, spec paras, diff.
- Gate launched in background on unmutated wt_review at 86ebe710, log gate_review.log.
- Candidate findings so far (to verify):
  - D-537 rationale cites D-534 for Simulation{M}'s meaning; D-534 text never names a Simulation parameter (C10 known).
  - D-537 rationale cites §9.8 for "its pool lives in the plane"; §9.8 has no pool (step 2 unratified in spec).
  - pending.md bullet stage stale: "prototype is in flight", cites D-534 not D-537 (bookkeeping, coordinator's).
  - §11.6 "after the binding's" vs three params B,G,ST.

## Milestone 2: gate, examples, battery, probes
- Gate at 86ebe710 on 1.13.5: 13666 assertions, all pass, 309.8 s (gate_review.log). Examples: 344 pass (examples_review.log).
- Battery: linkify no-op (git status clean), check_refs OK, check_rows OK, check_glossary --strict OK, check_bold OK. comment_check on 4 src files: OK.
- probe_dispatch.jl (both trees): loop untyped / on DeviceHandle / on DeviceHandle{<:Readout} attach and run. Narrowed on binding AND reads
  (DeviceHandle{<:Readout,<:Reader}, DeviceHandle{<:Enumerated,Nothing}) refused :no_loop by check_device, on base too (pre-existing). NoLoop refused.
- probe_construct.jl (both trees): Simulation{M,ST2}/{M,ST}/{M}(...) MethodError; only positional Simulation(model, ctl, run) builds, skips claim (base's default ctor did too).
  Published{ST} refuses ST2 snapshot. Per-frame bytes equal on both trees across attach/second attach/detach (976/1248/1520/1248).
  take_then_gather 0 B vs 16 B base; paced 2nd run with waiter 1525 vs 1541 B/frame. latest/wait infer Snapshot{ST}.
- Prose findings: §12.6 new paragraph sits between "four fields" and "Every other value belongs to one of the four"; "The one constructor" ambiguous vs five public methods.
- Mutants launched: stop_abstract barrier_restored default_ctors handle_st_middle publish_unasserted record_no_max plane_ctor_any (rmutants.out).

## Milestone 3: while mutants run
- Test review: new tests state property and cite; dataplane testset pins inference; devices test warms up and reads past 511; readers pin subsumes the old gather pin; localization block sits in an existing testset (name cites §9.8, §11.2, not §13.5; the comment does).
- Docs: D-537 rejected item names `sim.data_plane.publication::Publication{...}`, names absent from the code. Rationale "80 B a pass" is the audit's two-read case (my one-read probe: 16 B on base).
- Roadmap: "nothing else moved" sits after a list that includes the device's gather, which did move (80 B -> 0).
- C5 view: positional Simulation(model, control, run) bypasses claim, consistency and join_timeout checks; two simulations can share a model. Pre-existing via default ctor, but now written by hand; would fold the keyword body into the inner constructor.

## Milestone 4: mutants done, report
- rmutants.out, files dataplane devices readers localization roster lifecycle log trace bindings (2505 assertions):
  stop_abstract survives (equivalent: ::Snapshot narrows Union{Nothing,Snapshot{ST}} to Snapshot{ST});
  barrier_restored survives (neutral); default_ctors survives (MISSING PIN: mismatched pair buildable, nothing red);
  handle_st_middle survives (acceptable: check_device already refuses loops narrowed on G, both trees);
  publish_unasserted survives (C13, same bytes); record_no_max survives (equivalent, pre-existing);
  plane_ctor_any red: test_dataplane.jl:142, test_localization.jl:434.
- probe_share.jl: positional Simulation(model, Control(-1.0), run) builds on a claimed model, shares it, join_timeout -1; base same via default ctor.
- docstring_signatures: base vs wt differ by line shifts only.
- Worktree restored clean.

## Delta verification of 727b8ba1
- Constructor body: diff of 86ebe710's keyword body against the inner one (ctor_old.txt, ctor_new.txt) shows only the signature and the tail (new{M,ST} in place of the positional call). Checks, order and CAS position unchanged.
- API page (docs_api.jl, docenv_*, docs_build_*): constructor docstring absent from the page at 111f3d19 AND at 727b8ba1; struct docstring present on both. Doc keys base Tuple{M} where M<:Model{Float64}, fix Tuple{Model{Float64}}.
- docs_query.jl: Docs.doc(binding) (what ?Simulation prints) holds struct + constructor on both trees, 3530 chars each.
- docstring_signatures and docstring_roster: identical up to line shifts (docsig2_*.out, roster_*.tsv).
- Battery on the fix tree copy: linkify no-op, refs, rows, glossary strict, bold OK; comment_check sim.jl OK.
- Mutants launched: rmutants2.out (default_ctors2 positional_restored claim_dropped claim_after_new) on dataplane lifecycle diagnostics devices roster.
- rmutants2.out: default_ctors2 red (test_dataplane.jl:142, :143); positional_restored red (:142); claim_dropped red (test_lifecycle.jl:351, 356, 1102, 1113, 1132); claim_after_new survives (order matters only under a race; unpinned on base too).
- probe_share.jl on the fix tree: positional refused (MethodError). Worktree clean at 727b8ba1.
