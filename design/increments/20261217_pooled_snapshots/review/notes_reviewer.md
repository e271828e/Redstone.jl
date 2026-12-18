# Reviewer notes, cold review of pooled snapshots (a9d566fd..22f355b6)

## M0 setup
- Read prompt, code_rules whole, increment_rules stage 5, the record.

## M1 read the diff (src, tests, spec, log)
- Gate launched in background on wt_review at 22f355b6, log review/gate.log (perl alarm 1800).
- Examples env instantiated (review/examples_instantiate.log).
- Candidate findings so far:
  a. test_dataplane "two tasks in latest(sim)": timedwait 0.2 s => passes by timing (code_rules Tests 1). Could park via parked_in on the lock.
  b. spec §11.2 keeps "The exchange is wait-free in both directions" while latest(sim) now takes a lock and a take retries.
  c. latest(sim) reads first(plane.hazards) outside any lock; attach! push! may grow it (formal race; no observable fault expected).
  d. capture_snapshot! writes counter before table/writers: a throw mid-copy leaves the counter claiming a copy -> later takes skip. Only resize! can throw (alloc). Hardening.
  e. _status! resize! redundant with door's replacement (charter). Mutant to run.
- Protocol reading: hazard-pointer with SC store/load pairs; pick-ahead safe since latest changes only in _install!. No interleaving found yet.

## M2 gate and battery
- Gate at 22f355b6, Julia 1.13.5: 13720 assertions, all pass, 37 files, 300 s (review/gate.log).
- Battery from design/: linkify no-op (git status clean), check_refs OK, check_rows OK, check_glossary --strict OK, check_bold OK.
- comment_check.jl on the six touched src files: OK (base OK too). Width: no rule in code_rules; comment_check accepts.
- Examples runner launched in background (review/examples.log).
- More candidates:
  f. dataplane.jl:495 comment "A take copies through it, and so does the loop into a pooled snapshot" is false: capture_snapshot! has one caller, take_snapshot!; publish! writes fields directly.
  g. test_dataplane.jl new locals `stale` (lines 322, 329) and `state` (305, param 273) shadow imported API functions stale/state (code_rules Naming).
  h. D-541 says D-532 allows eight calls; D-532 and §12.6 list nine (stage! omitted). Check whether stage!(sim) allocates (a safepoint).
  i. gloss_table.md:187 still "the immutable per-boundary publication"; event_visibility_walkthrough.md:32-33 "a published value never changes"; test_dataplane.jl:105 testset "one immutable value per frame-top boundary" (pre-existing name).
- c. (hazards first() vs attach!) is outside D-532: attach! never overlaps a run, overlap at rest is outside the contract. No defect.

## M3 examples and probes
- Examples runner: 344 pass (review/examples.log).
- probe_lock_park.jl: the latest(sim) lock test parked on lk.cond_wait.waitq passes at tip (2/2).
- probe_alloc.jl (tip / base): publish! right after a roster-changing door 0 / 1840 B; after restore 0 / 1840; step! 990 frames 0 / 1.82 MB.
  Fallback deterministically reachable on one task: detached handle + 2 named slots -> pool 3 -> 4, step! allocated 1232 B.
- probe_replay.jl: replay! 1000 more frames: tip 22080 B, base 1270080 B (= 22080 + 1000 x 1248). The 22080 is pre-existing replay overhead, not publication. Quiet publication under replay: 0.
- probe_stage.jl: stage!(sim, "u"=>x) allocates 384 B, so it reaches a safepoint; D-541's omission of stage! is a count error only.

## M4 while the mutants run
- Mutants: review/mutant_review.py, mutants_review.sh, results review/mutants_review.out, logs review/logs/. Files: dataplane roster bindings devices trace lifecycle log diagnostics localization, on review/mut_tree (rsync copy of wt_review).
- Docs build launched (review/docs_build.log).
- j. D-539 / §11.6 bold "Every call on a device handle is a safepoint" + "Each handle primitive passes one before it stores the heartbeat": binding(handle) (devices.jl:245, a field read), stop!(handle) (230, lock+notify), peek(view, handle, snapshot) on a view that is not live (521, gather_cell only) call no _beat! and no GC.safepoint. port_views allocates. The record's "seven sites" are running, latest, pending, stage!, gather, report!, wait_next_snapshot.
- Interleavings: pick-ahead safe (latest changes only in _install!; pick excludes latest and named at scan; a slot can validly name only the current latest). Door replacement only drops from pool. Restore/replay/overlay go through publish!. Throw inside a take: slot stays named (pins one, bounded by slot count; detached -> fallback push), and the handle snapshot's counter is written before table/writers so a throw in resize! leaves a counter that makes later takes skip (hardening: write counter last). No realistic trigger shown.
- Children of the D-539/D-541 tests: devices file 16.8 s, lifecycle 16.9 s in the gate, so the 120 s bound has a wide margin.

## M5 mutants (9 routed files, 3304 assertions at tip)
- Docs build passes (review/docs_build.log).
- Red: take_skips_by_boundary (test_devices.jl:1269 only), take_keeps_time (test_dataplane.jl:376, via NaN), copy_shares_table (8 failures, test_dataplane 125/376, test_log).
- Survive, concurrency-only (acceptable, a forced schedule on one task cannot reach inside a copy or between the SC accesses): take_releases_early, sim_take_releases_early, install_scan_first, hold_store_release, sim_take_last_slot.
- Survive, redundant: status_no_resize (the door already sized every pooled vector).
- Survive, deterministic and testable => missing tests: sim_take_by_boundary, take_keeps_frame, take_keeps_pacer, install_no_fallback. probe_gaps.jl passes 4/4 at tip; running under each mutant now (review/probe_mutants.out), plus probe_lock_park under sim_take_unlocked.

## M6 probes under mutants (review/probe_mutants.out, logs/probe_gaps_*.log)
- probe_gaps.jl: each of the four survivors fails exactly its own check (line 24 sim_take_by_boundary, 33 take_keeps_frame, 36 take_keeps_pacer, 52 install_no_fallback); 4/4 at tip.
- probe_lock_park.jl under sim_take_unlocked: red (2 failed; logs/probe_lock_park_unlocked.log). The out-file line misread the summary; the log shows the failure, and a hand run shows the spawned latest(sim) done at once.
- Running sim_take_by_boundary and status_no_resize under the full suite (the sim.jl row) in background.

## M7 done
- Full suite under sim_take_by_boundary and status_no_resize: 13720/13720 pass, both survive the sim.jl row too.
- No julia of mine running; wt_review clean; mut_tree restored to the tip's src.
- Report handed back (no report file).

## D1 delta check of 1540d980
- wt_review moved to 1540d980 (detached). Battery OK, linkify no-op, comment_check OK on 4 src files.
- delta_run.sh: routed row (delta_routed.log), then mutants on dataplane / devices (delta_mutants.out).
- delta_child_inline.jl: with stop!'s and peek's safepoint removed and the call forced inline at the call site, both children exit 0 (inner calls _request_stop! / gather_cell stay outlined). The two survivors are accepted; their tests pin the property only.
- New: §11.1 bullet (spec.md 8374-8383) still bolds "Every handoff is one atomic reference operation", calls the snapshot reference release/acquire, and says the GC dissolves the reclamation problem (hazard pointers ...) just before saying snapshots need hazard slots.
- Nit: D-539 example comment (log.md:26686) "a heartbeat and an atomic load" is stale after D-540.
- Open point idea: detach the Collector before init! so the door sizes for an empty roster; then drop resize!.
- Routed row at 1540d980: 1952/1952 (delta_routed.log). Delta mutants all red where named (delta_mutants.out).
- delta_open_point.jl on a tree without the resize: the §12.3 test with the device detached before init! passes 7/7; parked_in(second, inspection.cond_wait) works, so parked_on duplicates parked_in.
- mut_tree restored; no julia of mine running. Delta report handed back.

## D2 delta check of 4a26bd04
- Routed row 1952/1952 (delta2_routed.log). Battery OK, linkify no-op. audit_fragments vs 1540d980: D-540 gains §11.1; D-539's code span changed (N2, intended).
- fill_keeps_shape on the routed row: 2 failed 5 errored (test_dataplane 416, 421 + 294/445; BoundsErrors in the log's WriterRow matrix via test_roster/test_trace). sim_take_unlocked: red at test_dataplane 497, 502.
- D-022 and D-023 both annotated by D-540; Amends and Spec field consistent with log_rules.
- Nit: _status! (sim.jl:2491) now indexes end-1/end on the door's length with no pointer to _fill_pool!.
