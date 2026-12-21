# Staging's garbage: the prototyper's notes

Worktree `wt/` detached at 3affcfbb (the drain's compile patch on 00dfae79).
My work is its uncommitted diff. Probes in `probes/`.

## 2026-12-21, start

- Read the rulings (real tree's notes_staging_garbage.md at 8bf5864f), the code
  rules, the prototype section of increment_rules, §9.8, §11.1, §11.4, D-202,
  D-537, the lateness report's 5.1/5.6 and its harness.
- Plan (approach P): the shim writes each value at its position's byte offset
  inside the cell, under the word, through the cell's address. The shim takes
  the writer `@nospecialize`, so the call into it is static and nothing boxes,
  and it specializes on the pairs' types alone, never on the writer's width.
  The word is reached through its address too (pointer atomics), so every
  taker uses one set of helpers whatever it knows of the cell's type.

## Milestone 1: the cell and the shim built

- Baseline (probes/base_call.jl): `stage!` was specialized only on its first
  pair, `Vararg{Pair}` unspecialized, so the pairs arrived boxed; the call
  overhead beside `_normalize` and `stage_batch!` is the 256 B.
- `StagingCell{B}`: `@atomic state::UInt8` first, `batch::B` inline. Helpers
  `_try_pending!`, `_wait_pending!`, `_wait_busy!`, `_leave!`, `_held_batch`,
  all through the cell's address. Values are written at Julia's own byte
  offsets, read off the cell's runtime type (`_batch_layout`), never stored.
- Shim: `stage_writes!` (writer `@nospecialize`, specialized on the pairs);
  clean call -> `_merge_cell!` with typed `unsafe_store!`s; any finding or
  conversion -> `_stage_findings!` (the old `_normalize` logic), which
  re-enters `_merge_cell!` dynamically with the converted pairs.
- Traps found: an `ntuple` closure capturing a type is a type per value (48 B
  + 48 B); `fieldcount(::DataType)` at run time allocates 128 B; an untyped
  `sizeof` left dynamic calls inside `pending`'s busy span. All fixed; the IR
  of `_merge_cell!`, `_pending_slot`, `_drain!` now shows only loads, stores,
  memset/memcpy/memmove between take and leave (probes/ir_*.ll).
- Clean stage of four: 0 B. Int to a Float64 face: 496 B (slow path).

## Milestone 2 (context 355k at the coordinator's reading)

- Routed files passed before the new tests: 3252 assertions (dataplane roster
  bindings devices trace lifecycle log diagnostics).
- Waiters (`_wait_pending!`, `_wait_busy!`) yield as they spin, so a test that
  holds the word from its own task and a `-t 1` run cannot deadlock a waiter.
- Docstrings: `stage!(handle)` gains the skip and the budget; `pending` gains
  that a read waits out a stage and can make a frame top skip.
- New tests: test_dataplane `dataplane_cell()` (budget pins, 4 stagers x 50k
  through one handle with torn/regressed counts, frame-top skip, door waits),
  test_trace replay skip. The first replay test hung: every replaying `step!`
  ends with the late discard, which waits, and the test task held the word.
  Rebuilt so the release happens inside the frame, on the loop task.
- Inspector: names none of DeviceHandle, pending, stage!, StagingCell. No pin bump.
- Probes ready: stage_sites_new.jl, timing_coarse.jl, first_stage.jl, hot_count.jl.
- Order now: gate (background), examples, mutants, readings; then probes.

## Milestone 3

- dataplane trace build under the gate flags: 1431 assertions, green
  (dataplane 128, trace 645, build 658: MixedSink builds at ProbeDual).
- Gate launched (probes/gate.out). Mutant driver probes/mutants.py on
  probes/wt_mut (10 mutants). Phase B ready: probes/harness/{rt2.jl,rt2.sh,
  phase_b.sh,libgcstamp.dylib}; rt2 copy has `device=hot` and `count=on`.
- Baseline: probes/baseline.patch (34 lines) on probes/wt_baseline: the
  drain spins on busy without a safepoint instead of skipping. The genuine
  `@atomic batch::B` field would need the shim typed on the writer to stay
  allocation-free (a handle parameter), so it is not a small patch.

## Milestone 4

- Gate green: 13785 assertions in 37 files (probes/gate.out). Examples:
  Longitudinal 344/344 (probes/examples.out). Both before the two test
  changes below; dataplane rerun after them: 130/130.
- Mutants (probes/mutants.out): vararg -> :531; closure_offsets -> :531 :533
  :541 :552; merge_alloc -> :533; wide_alloc -> :541; map_input_alloc -> :552;
  drain_ignores_busy -> skip test; door_tries -> door test; replay_ignores_busy
  -> trace replay test; stager_no_take and no_mask_clear SURVIVED.
- Fixes: concurrency test widened to 16 faces a stager (wide_root_inputs(32),
  Greedy); new testset "a stage into a drained cell starts a fresh batch".
  Rerun of the three mutants in probes/mutants2.out.
- Site table (probes/stage_sites_new.out), trace on and off alike: a staged
  frame adds 0 B to step!'s own; Int to Float64 adds 496 B; a face off the
  claim 451 B. Harness stage! clean 0 B, converting 496 B (harness_alloc.out).

## Milestone 5

- Concurrency test reworked: stagers run until 2000 frames are drained
  (yield every 64 stages). Now red under stager_no_take (:585) and
  drain_ignores_busy (:585 and the skip test); probes/mutants3.out.
  no_mask_clear red on the fresh-batch test (:593 :595), mutants2.out.
- dataplane under -t 1: 130/130 (t1_dataplane.out); -t auto: 130/130.
- Coarse (timing_coarse.out, ns): 4 faces stage 1 pair 76-79, 4 pairs 156,
  merging 155, Int->Float64 796; empty drain! 129-133, four pending +30-60.
  300 faces: 1 pair 253-256, 300 pairs 54 us (linear lookup), drain of 300
  pending about +1.8 us with the trace.
- hot_count.out: hot stager 23.2M stages in 3.9 s beside 200k unpaced frames:
  2607 frame tops skipped (1.3%), 0 GC, 0 B/frame. With 4 pending reads a
  pass: 3603 skipped (1.8%), 150 GCs from pending's own allocation.
- first_loop.out: a staging device's loop compiles in 182.6 ms for the first
  handle type, 17.9 ms for a second differing in one parameter.

## Final state at the stop (context 404k+), for a successor

Base dir B = /Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage

- Worktree: B/wt, detached at 3affcfbb; the increment is `git diff` there
  (10 files, +414 -88). Not rebased. Master is now ec118d9d (the drain
  compile's review fix): its `_precompile_feed(feed, plane, trc)` precompiles
  `_discard_staged!` with `(typeof(writer), DiagCell, Int)`. This diff CHANGES
  `_discard_staged!`'s arguments to `(take::F, writer, cell, frame)` with
  `take` = `_try_pending!` (frame top) or `_wait_pending!` (late discard), so
  that precompile tuple must gain `typeof(_try_pending!)` first on rebase.
  My hunks in master's four files: src/trace.jl none; src/sim.jl
  `_reset_periphery!` + `_empty_cell!`, `stage!(sim, …)`, `_replay_drain!`'s
  comment and two calls, `_discard_staged!`, `_discard_late_staging!`'s two
  calls; test/test_roster.jl five `cell.pending` reads -> `staged_batch`;
  test/test_trace.jl new `release_held`/`release_model`/
  `trace_discarded_inflight_staging` and its call in `test_trace()`.
- Verdicts: gate 13785/13785 in 37 files (B/probes/gate.out) and examples
  Longitudinal 344/344 (B/probes/examples.out), both on the tree before the
  last two test edits (fresh-batch testset added, concurrency test reworked);
  after them dataplane 130/130 at -t auto and at -t 1 (B/probes/t1_dataplane.out).
  The gate has NOT been rerun on the final tree: owed.
- Mutants: driver B/probes/mutants.py (runs on B/probes/wt_mut, a copy of wt
  with the final test_dataplane.jl; `python3 mutants.py [names]`). Results:
  B/probes/mutants.out (first round), mutants2.out, mutants3.out. Every mutant
  red on the final tests: vararg :531; closure_offsets :531 :533 :541 :552;
  merge_alloc :533; wide_alloc :541; map_input_alloc :552; drain_ignores_busy
  concurrency + skip test; stager_no_take concurrency :585 (probabilistic,
  red on one run); door_tries door test; replay_ignores_busy trace replay
  test (errored at `only`); no_mask_clear fresh-batch test :593 :595.
  Line numbers are wt_mut's at the time of each run.
- Probes and outputs (all in B/probes): base_call.jl (baseline 256 B source;
  output in the report), facts.jl, smoke.jl, where112*.jl, busy_ir.jl,
  busy_ir_dump.jl -> ir_merge_cell.ll ir_pending_slot.ll ir_drain.ll,
  stage_sites_new.jl -> stage_sites_new.out, harness_alloc.jl ->
  harness_alloc.out, timing_coarse.jl -> timing_coarse.out, hot_count.jl ->
  hot_count.out, first_loop.jl -> first_loop.out, first_stage.jl ->
  first_stage.out (300 faces only; the 4-face runs fail on the probe's own
  final @assert, which expects b2 == 1.0 though the four-pair call sets it to
  4.0: drop the assert's b$n term for n == 2 and rerun the six 4-face lines).
- Phase B (not run): B/probes/harness/{rt2.jl (lateness harness copy with
  device=hot and count=on), rt2.sh, summ.py, gcstamp.c, libgcstamp.dylib,
  phase_b.sh}. Run: `cd B/probes/harness; pmset displaysleepnow; caffeinate -i
  sh phase_b.sh ../phase_b.out 3; caffeinate -u -t 2` in the background. Rows:
  hil_ruled (wt, device=hil), hot_ruled (wt, device=hot count=on: skips and
  late frames), hot_baseline (B/probes/wt_baseline = wt + B/probes/baseline.patch,
  the drain spinning on busy without a safepoint, device=hot). wt_baseline is
  a copy of wt taken before the last test edits; only its src matters.
- Not done: gate on the final tree; the 4-face compile figures; phase B.

## Successor, 2026-12-21: milestone 1, rebased

- Saved the diff on 3affcfbb as probes/prototype_on_3affcfbb.patch (814 lines,
  reverse-applies). Reset wt to ec118d9d, `git apply --3way`: every file clean,
  no textual conflict. Semantic conflict: master's `_precompile_feed` precompiles
  `_discard_staged!(writer, DiagCell, Int)`, which the 4-argument method missed.
- Item 2 shape: `_discard_staged!(writer, cell, frame)` tries (master's
  signature, so its precompile and pins stand); `_discard_late_batch!` waits;
  both end in `_discard_held!`. `_replay_drain!` and `_discard_late_staging!`
  call them.
- New test in dataplane_cell: "a stager waits out a stage in flight, yielding,
  ..." with an `@async` stager and one `yield()`, deterministic.
- Moved to master's tip 6169982b (holds c9f3e10a, the discard-count pin after
  the replayed frames; 38b835f9, dc1a05c4): diff saved as
  probes/prototype_on_ec118d9d.patch, reapplied clean.
- Tip's code_rules gained the generator sentence. `_typed_positions` and
  `_store_values!` pass `_unrolled*` a closure reading `writes`, the tuple type:
  to be rewritten as `for` loops. first_stage_all.sh times the closures first
  (first_stage_closures.out); probe's assert fixed for n = 2.
- probes/wt_master: `git archive 6169982b` (pending path identical to ec118d9d).

## Successor: milestone 2

- Generators `_typed_positions`, `_store_values!` rewritten as `for` loops (the
  tip's rule). first_stage_closures.out vs first_stage_loops.out: the first
  four-pair call 65-87 ms -> 34-55 ms; load 6-11 (other sessions), noisy.
- Item 4 probes: sigatomic_yield.out (count per task across 2000 yields and
  4 threads, others clean; a forced SIGINT, 8 in 0.4 s, is thrown inside a
  mask and clears the count). IR of _empty_cell!, _discard_staged!,
  _discard_late_batch!, _discard_held!, _wait_pending! (ir_*.ll, busy_ir2.jl):
  no call, yield or safepoint between cmpxchg and the release store. The
  `_merge_cell!` comment claiming the mask keeps a forced interrupt off was
  false: corrected.
- Item 5 (pending_alloc.jl): master 0 B/0 not pending, 192 B/6 (Float64),
  224 B/6 (SVector3) pending; increment 32 B/1, 48 B/1 not pending, 80 B/4,
  128 B/4 pending.
- eager_callee.out: compiling a caller compiles its static callees on an
  untaken branch, so the late-staging row reaches its staging body
  dynamically (rt2.jl `LateStager`, keys late_s, precompile).
- New pin in test_trace: "a replaying advance's tail waits out a stage in
  flight and discards its batch" (late_tries mutant). mutants.py updated.
- wt_mut synced to wt; wt_baseline rebuilt from wt + baseline.patch.

## Successor: milestone 3

- Comment check on the touched files: three new items over the limits
  (`_try_pending!`'s trap, `_merge_cell!`'s comment, `_stage_findings!`'s
  docstring) shortened; findings now equal master's (comment_check_*.out).
- late_discard_compile.out: the tail compiles `_discard_late_batch!` once per
  writer type, 4.4 ms (device) and 5.2 ms (harness), outside any frame.
- Routed row (dataplane roster bindings devices trace lifecycle log): 2019/2019
  (routed_final.out). -t 1, dataplane trace: 785/785.
- Mutants (mutants_final.out), all red: vararg :538; closure_offsets :538 :540
  :548 :559; merge_alloc :540; wide_alloc :548; map_input_alloc :559;
  drain_ignores_busy :585 :611 :612 :616; stager_no_take :585 :630 on 5 of 5
  runs; door_tries :647 :651; replay_ignores_busy trace :1306 :1330;
  late_tries trace :1326; no_mask_clear :596 :598.
- Gate and examples launched on the final tree (gate_final.out,
  examples_final.out).

## Successor: milestone 4, phase A's remainder done

- Final base 6169982b. Gate 13798/13798 in 37 files (probes/gate_final.out);
  examples Longitudinal 344/344 (probes/examples_final.out). Final diff saved
  as probes/prototype_on_6169982b.patch (868 lines; 10 files, +480 -85).
- Phase B ready, not run. rt2.jl gained `device=late` (LateStager, keys
  late_s, precompile=on|off); phase_b.sh gained rows late_ruled and
  late_ruled_pre. Fixed in rt2.jl: `count=on` never took effect, since
  `count_drains!` ran inside `main` (world age); now at top level. Smoke,
  6 s a row (phase_b_smoke.out, phase_b_smoke_hot.out): every row RESULT,
  no error; hot_ruled counts 12000 tried, 78 skipped (both writers).
- Run: cd probes/harness; pmset displaysleepnow; caffeinate -i sh phase_b.sh
  ../phase_b.out 3; caffeinate -u -t 2   (in the background; 15 runs).

## Successor, resumed: the user's five rulings (2026-12-21)

- Ruling 2 done: no `sigatomic` in `_merge_cell!` or `_pending_slot`; the guard
  stated once above `_try_pending!` (no call, allocation, yield or safepoint;
  a forced interrupt leaves the word busy for good). §12.4/D-268 dropped from
  the two citation tags.
- Ruling 4 done: `_pending_slot` takes once for the bit (`_copy_slot!` with a
  null destination) and returns before any allocation; a set bit allocates
  the buffer and takes again to copy. New testset "a `pending` read that finds
  no value allocates nothing" (4 pins); mutants pending_alloc_first,
  pending_bit_ignored added to mutants.py.
- Ruling 5 probing: probes/precompile_variants/{without,with}.jl,
  probes/precompile_probe.sh -> precompile_probe.out.
- Ruling 5: kept. precompile_probe.out (quiet, load ~2): first one-pair
  `stage!` 93-111 ms without the lines, 3.8-5.4 ms with, both routes, 4 and
  300 faces; precompile and load 15.3-15.6 s without, 15.6 s with; load 0.24 s
  both. Four pairs (27-36 ms) and Int (23-29 ms) unchanged: not covered.
- IR (busy_ir3.jl): `_copy_slot!` and `_merge_cell!` busy spans hold only
  loads, stores, memmove/memset; yields on the retry path only.
- Revised tree: routed + precompile 2025/2025; mutants_rev.out all red
  (pending_alloc_first :569 :570 :572 :573; pending_bit_ignored :572 :573);
  gate 13803/13803 in 37 files (gate_rev.out); examples 344/344.
- pending_alloc_rev.out: 0 B/0 not pending, 80 B/4 and 128 B/4 pending.
- probes/prototype_final.patch (905 lines; 11 files, +501 -85) applies with
  `git apply --check` to master's tip 85825db3 (probes/tip_export).
- wt_baseline rebuilt from the revised tree + baseline.patch.

## Successor: phase B run (probes/phase_b.out), 15 RESULT lines, load 2.4-3.0

- min/median/max of three: hil_ruled 0 B, 0 GC, worst 63.5/64.6/78.6 us,
  p999 19.7/24.1/28.2, 0 late, overruns 0/0/2, peak debt 0/0/18.5 us.
- hot_ruled 0 B, 0 GC, drains skipped 3790/3945/4124 of 60000 hot-writer tops
  (tried 120000 counts the harness writer too); worst 65.5/946.5/979.7 us,
  late 0/9/11, overruns 0/3/3, peak debt 0/912.5/949.8: one stall per run in
  reps 1 and 3 (late_other 1, then a chain), compute_max 640 us. Not rerun.
- hot_baseline 0 B, 0 GC, worst 49/52.4/60.3, 0 late, no overrun.
- late_ruled first_stage_ms 36.2/36.4/37.2, late_ruled_pre 9.6/9.8/10.1; both
  0 GC, 0 late, peak debt 0; B/frame 125 and 15 (the compile's garbage).

## Successor: the hot stall's attribution rerun

- rt2.jl gained (harness only; copy before at rt2_before_attribution.jl): the
  loop's thread id, stickiness and moves (noted at each stamp); the hot
  device's passes on the loop's thread and its thread changes; the worst
  frame's index, time, lateness, compute; with count=on, whether its top
  skipped the hot writer and the skips within 2 frames (SKIP_TOPS).
  phase_b2.sh: hot_ruled_count, hot_ruled_nocount, hot_baseline, 5 repeats.
- Smoke 6 s (phase_b2_smoke.out): loop on thread 1, sticky, no moves; hot
  device 0 passes on the loop's thread, 0 thread changes.
- First rerun stopped by the coordinator (display woken by the user at
  16:19:18): probes/phase_b2_disturbed.out, not tabulated. Rerun into
  probes/phase_b3.out.
- phase_b3.out, 16:23:44-16:40:07, display off throughout (pmset log), 15
  RESULT. Loop thread 1, sticky, 0 moves in every run; hot device 0 passes on
  the loop's thread, 0 thread changes. hot_ruled_count: stalls in reps 1 and 4
  (1069 and 886 us, 12 and 9 late, at 6.6 s and 7.1 s; worst top not skipped,
  no skip within 2 frames; compute_max 654/648 us). hot_ruled_nocount: rep 1
  218.5 us, 1 late, 1 overrun at 51.1 s. hot_baseline: none. With phase B:
  count=on 4 of 8 runs stalled, baseline 0 of 8. Not separated; not rerun.
