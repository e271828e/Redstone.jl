# Cold review of staging's garbage (e2185ca0): notes

Worktree: `../review_wt`, detached at e2185ca0, root Manifest copied in.
Machine: arm64, 10 cores, 16 GB (4 test workers), julia 1.13.5.

## Milestones

- Read notes_staging_garbage.md, code_rules.md, increment_rules step 5 and the
  prototype section, the code diff, D-545 and the spec lines added by fc2cc5b5.
- Gate started in the background: `gate.out` here.

## Leads from the first read (to check)

- Busy spans hold libc calls: `Libc.memset` in `_merge_cell!` (on an empty
  cell), `unsafe_copyto!` (memmove) in `_copy_slot!`, and maybe a memcpy for
  `_held_batch` of a wide batch. Spec §11.4 says "no call". Check the IR.
- Door test: kill rests on 0.2 s. Try the `@async` + `yield()` pattern on the
  real code and on `door_tries`.
- No test seen that `pending` waits out a busy word (mutant: `_copy_slot!`
  tries). Check test_devices.
- Ordering mutants (monotonic leave / monotonic CAS) on arm64.

## Gate (milestone 2)

- `gate.out`: 13 803 assertions, 37 files, 0 failed, 318.9 s, -t auto. EXIT 0.

## Facts and findings so far

- p1_facts.jl / .out: layout matches (state at 0, batch at 8, mask at 64 for
  the 5-face mixed writer), `isbitstype(B)`; duplicate face, Symbol keys,
  SubString key, zero pairs, `stage!(sim, two pairs)` all 0 B.
- FINDING (defect): a `convert` that returns another type than its target is
  stored raw. `Narrow -> Float32` gave a = 1.0000002302229405; `Wide -> NTuple{3}`
  wrote 24 bytes over a, b and c[1] in the batch. Old code was type-safe
  (Batch construction converted the tuple). Fix: typeassert / check
  `typeof(converted) === declared` in `_stage_findings!`, a mismatch finding.
- FINDING (budget wording): p2_wide/p3_where: through a wrapper, 32 pairs 0 B;
  33+ pairs allocate at the caller's splat (literal 33-pair call 0 B); past
  ~64 pairs `_value_offsets` allocates (~17 B a pair, 5120 B at 300), p3b.
- p4_ir.jl -> ir/: busy spans in native code hold `bl _memcpy` (drain300,
  discard*300), `bl _bzero` (merge into empty cell), `bl _memmove`
  (copy_slot). No Julia call, no safepoint, no allocation. casab/stlrb
  (acquire CAS, release store) everywhere. Spec says "no call": wording.

## Milestone 3

- examples.out: 344 passed, EXIT 0.
- p5_stress.jl (4 stagers x 9 faces incl. SVector{3}, 2 pending readers, the
  loop): 6 runs at -t auto (10 threads, ~8M stages per stager each), 2 at -t 1:
  no torn drain, no torn pending SVector, no regression, last levels land.
  (First version stopped readers after the last frame: a read made the last
  drain skip, `landed=false`; that is the design, fixed in the probe.)
- p6_convert.jl / .out: parent (b6857369) converts Narrow to 0.1000000015 and
  throws MethodError for Wide, leaving pending b, c intact. Tip: a = 5.1e-315,
  Wide overwrites pending b (7.0 -> 5.0) and c[1] (1.0 -> 5.0), applied. HUGE=1
  (a 512 B return): segfault, exit 139. DEFECT confirmed.
- mutants_review.py running in background -> mutants_review.out.

## Milestone 4

- p7_door.jl: the `@async` + one `yield()` pattern for the door: real code
  green 50/50 at -t 1 and -t auto; `door_tries` (in-process) red 50/50 on
  both `parked` and `empty`. It can replace the 0.2 s window.
- p8_pending_wait.jl: no test pins that `pending` waits out busy. Candidate
  pin (hold busy, `@async pending`, yield, `!istaskdone`, leave, Some(1.0)):
  real green 30/30; `pending_tries` and `reader_no_take` red 30/30 on
  `parked`, both layouts.
- comment_check: src identical to parent (build.jl:70 pre-existing); touched
  tests 24 over, same count as parent.
- Comment `DiagCell` "Single-writer, so it takes no lock" now false for a
  device cell too (ruling 3, §11.8's new sentence).
- p9_badslot: `pending(handle, bad slot)` on an empty cell: parent `nothing`,
  tip BoundsError. Unrecorded behavior change (minor, arguably better).
- Roadmap row 5 still reads "the code not yet" (8cfdd5e7 updated only
  pending.md and the notes).
- stall.sh written: 10 x (hot_ruled_nocount on review_wt, hot_spinning on
  probes/wt_baseline), interleaved. To run last.

## Milestone 5: mutants, partial; hangs

- Killed orphans 37403, 37404 (parent 1, cwd review_mut, idle, ~40 min old):
  left by `type_check_dropped`, whose line has no total (its driver died,
  likely on memory corrupted by raw stores of an Int into a Float64 slot; red
  lines test_dataplane 87, 91, test_devices 1423, 1427 still printed).
- `wait_busy_no_yield` hung as predicted (the stager test's @async stager
  spins forever on its thread): worker 44144 at 100 % CPU for 12 min, killed
  by pid; the driver records it as a dead worker. Red by hang.
- Ordering mutants survive the test files but p5_stress catches them:
  leave_monotonic torn=3 torn_pending=20; cas_monotonic torn=7 torn_pending=94.
  leave_before_copy red at test_dataplane.jl:598 and torn in the stress.

## Milestone 6: mutants complete (mutants_review.out)

| mutant | result |
|---|---|
| pending_tries | survived (missing test; p8 pin kills it) |
| reader_no_take | survived (missing test; p8 pin kills it) |
| pending_leaves_empty | red: dataplane 574, 609, 611, 647, devices 1423-1477 |
| drain_leaves_pending | red: dataplane 609, 611 |
| leave_monotonic | survived the tests; p5_stress torn 3 and 2, torn_pending 20 and 159 |
| cas_monotonic | survived the tests; p5_stress torn 7 and 3, torn_pending 94 and 138 |
| leave_before_copy | red: dataplane 598 (four stagers); stress torn 1 and 1 |
| type_check_dropped | red: dataplane 87, 91, devices 1423, 1427; driver died, orphans left |
| findings_no_merge | red: dataplane 87, devices 1423-1427, roster 113-249 |
| mask_clear_always | red: dataplane 65, 66, 599, 628, 629, 647 |
| wait_busy_no_yield | red by hang (worker killed at 12 min, ProcessExitedException) |
| empty_cell_keeps | red: dataplane 49, 664, lifecycle 1082 |
| discard_held_keeps | red: trace 986, 1161-1330 |
| empty_stage_merges | survived (a zero-pair stage leaves the word pending: an empty record) |
| pending_no_second_check | survived (race only: drained between the two takes) |
| no_workload_stage | survived (precompile test runs the workload, so it cannot see it) |
| no_precompile_stmt | survived (no pin on the device route's first stage) |

- Routed -t 1 x3 started in background -> routed_t1.out.

## Milestone 7
- routed_t1.out: 3 runs at -t 1, 2025 assertions in 8 files, all green.
- stall_smoke.out: harness works on both trees (6 s rows).
- Timing run launched 19:32:17: stall.sh stall.out 10, display asleep.

## Milestone 8: the stall (stall.out, clean: display off 19:32:18 to 19:54:08)

| rep | ruled, no counter: worst µs / >200 / peak debt / longest compute | spinning drain: same |
|---|---|---|
| 1 | 268.2 / 1 / 158.2 / 558 | 857.1 / 18 / 829.0 / 754 |
| 2 | 49.8 / 0 / 0 / 471 | 51.9 / 0 / 0 / 468 |
| 3 | 1142.1 / 16 / 1081.7 / 715 | 68.4 / 0 / 0 / 479 |
| 4 | 1095.9 / 13 / 988.1 / 639 | 1325.3 / 11 / 1241.1 / 743 |
| 5 | 66.2 / 0 / 0 / 458 | 50.0 / 0 / 0 / 475 |
| 6 | 49.0 / 0 / 0 / 475 | 91.0 / 0 / 1.9 / 493 |
| 7 | 75.9 / 0 / 0 / 474 | 103.1 / 0 / 0 / 469 |
| 8 | 155.4 / 0 / 131.9 / 679 | 51.5 / 0 / 0 / 475 |
| 9 | 351.8 / 3 / 276.8 / 595 | 97.3 / 0 / 0 / 495 |
| 10 | 59.8 / 0 / 0 / 474 | 62.5 / 0 / 0 / 485 |

No collection, 0 B a frame, the hot device never on the loop's thread, in all 20.
Runs with a frame >200 µs late: ruled 4/10 (two over 1 ms), spinning 2/10 (both
over 1 ms). Fisher two-sided p ~ 0.63. The spinning drain stalls too: the stall
does not blame the try-only drain against its alternative, nor the counter
alone. Not separated: the hot stager's presence from the machine (no row
without it was run), nor the counter's own share (no counted row run).

Worktrees left for the delta check: review_wt, review_mut (clean), review_base.
No julia process of mine remains.
