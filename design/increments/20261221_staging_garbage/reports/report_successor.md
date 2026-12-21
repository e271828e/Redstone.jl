## 1. Worktree state and verdicts

The rebase is done and the gate and the examples pass on the final tree. Phase B is ready and has not been run.

- **Worktree:** `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/wt`, detached at master's tip `6169982b`. The increment is its uncommitted diff: 10 files, +480 −85. The untracked `Manifest.toml` is kept. Nothing is committed.
- **Files:** `src/dataplane.jl`, `src/devices.jl`, `src/sim.jl`, `test/test_dataplane.jl`, `test/test_devices.jl`, `test/test_diagnostics.jl`, `test/test_lifecycle.jl`, `test/test_roster.jl`, `test/test_trace.jl`, `test/utils.jl`.
- **Saved diffs** (all under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/`):
  - `prototype_on_3affcfbb.patch`: the predecessor's diff, 814 lines, checked whole by a reverse apply.
  - `prototype_on_ec118d9d.patch`: the intermediate diff.
  - `prototype_on_6169982b.patch`: the final diff, 868 lines.
- **Gate** (the full command from `code_rules.md`): 13798/13798 assertions in 37 files, 285.5 s (`probes/gate_final.out`).
- **Examples:** Longitudinal 344/344 (`probes/examples_final.out`).
- **Routed row** (`dataplane roster bindings devices trace lifecycle log`): 2019/2019 (`probes/routed_final.out`).
- **`-t 1`**, `dataplane trace` under the gate's flags: 785/785. Both new tests rely on task order, so this run matters.
- Notes milestones 1–4 are appended to `notes_prototype.md`.

## 2. The rebase

- I moved the worktree with `git reset --hard`, then `git apply --3way` of the saved patch, then `git reset`. I avoided `git stash`, because its ref is shared with the real repo.
- **To `ec118d9d`:** every file applied clean, with no textual conflict.
  - The semantic conflict: master's `_precompile_feed` calls `precompile(_discard_staged!, (typeof(writer), DiagCell, Int))`. The predecessor's 4-argument `_discard_staged!(take, writer, cell, frame)` matched no such method, so that precompile compiled nothing.
  - Resolved by item 2's shape, which restores the 3-argument signature.
- **To `6169982b`** (holds c9f3e10a, 38b835f9, dc1a05c4): clean again.
  - c9f3e10a's new assertion passes on my tree: after the replayed frames, the count of `_discard_staged!` specializations is still the door's.
- **The tip's new generator rule** applied to two generators of the predecessor's:
  - `_typed_positions` and `_store_values!` passed `_unrolled_tuple`/`_unrolled` a closure that reads `writes`, the pairs' tuple type.
  - I rewrote both as `for` loops. Figures under reading 4.
  - `_value_offsets`'s closure reads only `$i`, so it stands.

## 3. Readings

**Reading 1: `_discard_staged!`'s shape (item 2).**
- **Seam:** the replay's discard at a frame top, which tries, against the discard at a replaying advance's tail, which waits.
- **Taken:**
  - `_discard_staged!(writer, cell, frame)` keeps master's signature and calls `_try_pending!`.
  - The tail calls a new `_discard_late_batch!(writer, cell, frame)`, which calls `_wait_pending!`.
  - Both end in `_discard_held!`, which copies the mask, leaves the word empty and reports.
  - Master's precompile tuple stands unchanged, and so do the two `specialization_counts` pins, c9f3e10a's included.
- **What it costs:** the late discard compiles once per writer type at the first replaying advance's tail: 4.4 ms for a device writer, 5.2 ms for the harness writer.
  - That is in the tail's masked bookkeeping, after the last frame, and never inside a frame. No pin breaks.
  - Under `run!` it lands after the run's last frame.
  - Under a script that drives a replay with one `step!` per frame, it lands once, between the first `step!` and the next.
- **Rejected:** `(take, writer, cell, frame)`, the predecessor's.
- **Probe:** `probes/late_discard_compile.jl` and `.out`, plus the gate.
- **Hunks under the alternative:**
  - `src/trace.jl`: both precompile tuples gain `typeof(_try_pending!)` first.
  - `src/sim.jl`: the two calls in `_replay_drain!` and the two in `_discard_late_staging!` carry the take.
  - The tail's `_wait_pending!` variants are further `_discard_staged!` specializations, so c9f3e10a's `discards() == discard_count + 3` would read +6 and go red.
  - Unless the door also precompiled the waiting variant, which is a compile at a door and unruled.

**Reading 2: the masked span and the wait (item 4).**
- **From the code: yes, three callers reach `yield()` while masked.**
  - `_merge_cell!` and `_pending_slot` open `sigatomic_begin` before their wait (`_wait_busy!` or `_wait_pending!`).
  - `_discard_late_batch!` runs inside `run!`'s and `step!`'s masked tails (`sim.jl` 1589 and 2046).
  - `_empty_cell!` (the doors' `_reset_periphery!`) and the test helper `staged_batch` wait unmasked.
  - The frame-top takers (`_drain!`, `_discard_staged!`) only try.
- **Taken: sound as built.** The mask count belongs to the task.
  - The §12.4 comment (`sim.jl` 1863–1864) says "The count is per task. A spawned task starts at 0, and a masked lock wait leaks nothing to the thread's next task".
  - The tails already park masked on `@lock control.wake`.
  - Probe `sigatomic_yield.jl`: a masked task yielded 2000 times. At `-t 4` it ran on threads 2–5 and ended its mask without error. 200 tasks meanwhile read a count of 0. The same holds at `-t 1`.
  - Each wait yields only before its take succeeds.
  - IR of `_merge_cell!`, `_pending_slot`, `_drain!` (the predecessor's dumps) and of `_empty_cell!`, `_discard_staged!`, `_discard_late_batch!`, `_discard_held!`, `_wait_pending!` (`probes/busy_ir2.jl`, `ir_*.ll`): no call, yield or safepoint between the `cmpxchg` and the release store.
- **Found on the way:** the predecessor's comment "the mask keeps a forced interrupt off the span the word is busy" is false.
  - Probe: 8 SIGINTs, 50 ms apart, into a masked span. Julia force-throws inside the mask and clears the count.
  - What keeps an unforced interrupt out of the busy span is that the span holds no safepoint. The mask defers one only if a later edit adds a safepoint there.
  - I corrected the comment above `_merge_cell!` and changed no code.
  - The hazard is under section 9.
- **Rejected:** a mask from the take alone (mask, CAS, and on failure unmask and yield).
  - It cannot remove the masked waits in the tails, which are masked for their own reasons.
  - It adds a mask per retry.
- **Hunks under the alternative:** `_wait_busy!` and `_wait_pending!` would each open the mask on success. `_merge_cell!` and `_pending_slot` would drop their `sigatomic_begin`. The tail's wait stays masked.

**Reading 3: proving a stager waits, without timing (item 3).**
- **Seam:** a stager that meets busy must wait out the busy word, and the test must prove it waited.
- **Taken:** the test holds the word, starts an `@async` stager and calls one `yield()`.
  - The stager is sticky to this thread and queued ahead of the test task, so it has met the busy word when the yield returns.
  - The test asserts `!istaskdone(stager)`, releases the word, and checks the merge.
  - The same test pins that a waiter yields: a pure spin would hang it.
- **Rejected:** the door test's `timedwait(…, 0.2) === :timed_out`. A loaded machine can let its mutant pass.
- **Probe:** `stager_no_take` red on 5 of 5 runs (`probes/mutants_final.out`).
- **Hunks:** one testset in `dataplane_cell()`. The concurrency test is kept, and it was red on all 5 runs too.

**Reading 4: the two generators under the tip's rule.**
- **Taken:** `for` loops building the tuple and the block.
- **Rejected:** closures over the tuple type, which compile again per call shape.
- **Probe:** `first_stage_closures.out` against `first_stage_loops.out`. A writer's first four-pair `stage!` went from 65–87 ms to 34–55 ms. The load average was 6–11 from other sessions, so the figures are noisy.
- **Hunks:** `_typed_positions`, `_store_values!`.

## 4. `pending`'s figures (item 5, nothing changed)

One `pending(handle, slot)`, warmed up, read through `allocated_bytes` and `@allocations` (`probes/pending_alloc.jl`). The master figures come from `probes/wt_master`, a `git archive` of `6169982b`. Its `pending` path is byte-identical to `ec118d9d`'s.

| face | master | this tree |
|---|---|---|
| Float64, not pending | 0 B, 0 objects | 32 B, 1 object |
| SVector{3,Float64}, not pending | 0 B, 0 objects | 48 B, 1 object |
| Float64, pending | 192 B, 6 objects | 80 B, 4 objects |
| SVector{3,Float64}, pending | 224 B, 6 objects | 128 B, 4 objects |

With nothing pending, a read allocates now where master's did not: the copy buffer is made before the take whatever the cell holds.

## 5. The first `stage!`'s compile, 4 and 300 faces

Fresh process each, `--startup-file=no`, final tree, figures in ms (`probes/first_stage_loops.out`). Load average 6–11. The probe's assertion is fixed for n = 2.

| faces, route | first `stage!` | shim alone, then first | ahead, then first | first four pairs | first Int |
|---|---|---|---|---|---|
| 4, harness | 188.1 | 135.5, 7.9 | 222.6, 7.1 | 33.6–50.1 | 23.2–47.4 |
| 4, device | 138.6 | 115.1, 6.4 | 167.7, 7.3 | 35.5–43.4 | 24.0–47.8 |
| 300, harness | 142.5 | 165.6, 7.7 | 191.9, 7.6 | 42.6–45.7 | 30.5–39.2 |
| 300, device | 189.1 | 154.1, 7.1 | 213.5, 7.9 | 44.2–55.3 | 39.9–73.8 |

- The first `stage!` no longer grows with the writer's width: 4 faces cost as much as 300.
- The shim's one-time compile dominates. `_stage_findings!` is compiled with it, since compiling a caller compiles its static callees even on a branch never taken (`probes/eager_callee.out`).

## 6. Pins and their mutants, final tree

All runs are in `probes/mutants_final.out`; line numbers are the final tree's.

- `stage!` allocates nothing, four mixed-type pairs into an empty cell: `vararg` :538, `closure_offsets` :538.
- Merge into a pending batch with a Symbol key: `merge_alloc` :540, `closure_offsets` :540.
- One face of a 300-face writer: `wide_alloc` :548, `closure_offsets` :548.
- `map_input` end to end: `map_input_alloc` :559, `closure_offsets` :559.
- Concurrency (4 stagers × 16 faces, 2000 drained frames): `drain_ignores_busy` :585, `stager_no_take` :585 (5 of 5 runs).
- A stage into a drained cell starts a fresh batch: `no_mask_clear` :596 :598.
- A frame top that meets a stage in flight leaves the whole set to the next top: `drain_ignores_busy` :611 :612 :616.
- New: a stager waits out a stage in flight, yielding, and merges: `stager_no_take` :630 (5 of 5 runs).
- A door waits out a stage in flight and leaves every cell empty: `door_tries` :647 :651.
- A replaying frame top skips a stage in flight, discarded at the next top: `replay_ignores_busy` `test_trace.jl:1306`.
- New: a replaying advance's tail waits out a stage in flight and discards its batch: `late_tries` `test_trace.jl:1326`. `replay_ignores_busy` is also red at :1330.
  - Ruling 4 makes everything outside a frame wait, and nothing pinned that this discard does.
  - The test schedules an `@async` release from inside the last frame. The loop returns with no yield, so the release runs only when the tail's wait yields.

## 7. Ready for phase B

**Rows** (`probes/harness/phase_b.sh`, three repeats each, interleaved; cells=10240, hz=1000, busy=0.8, 60 s, log off):
- `hil_ruled`
- `hot_ruled` (`count=on`)
- `hot_baseline`
- New: `late_ruled` (`device=late late_s=5 precompile=off`)
- New: `late_ruled_pre` (`precompile=on`)

**The new device**, `LateStager` in `probes/harness/rt2.jl`:
- It starts staging its four inputs at every boundary `late_s` seconds into the measured run.
- Its staging body is reached through a dynamic call, so that body and its `stage!` compile inside the paced run, on the device's task. A static call would compile them at the warm-ups.
- `precompile=on` makes the probe call `precompile(stage!, (typeof(handle), <the four Pair types>...))` before the measured run. That compile lives in the probe alone.
- Its result line adds `first_stage_ms`, `stages`, and the existing `peak_debt_us` and `late_over_tol`.

**Fixed in the harness:**
- `count=on` never took effect. `count_drains!` ran inside `main`, so its `@eval`'d `_drain!` was in a newer world than the loop's. It now runs at top level.
- `drains_tried` counts both writers.

**The baseline:** `probes/wt_baseline` is rebuilt from the final tree plus `probes/baseline.patch`, 18 lines of difference in `src/dataplane.jl`. Its drain spins on busy without a safepoint.

**Smoke, 6 s a row:** every row printed its result line with no error (`probes/phase_b_smoke.out`, `probes/phase_b_smoke_hot.out`). `hot_ruled` counted 12000 drains tried and 78 skipped at 0 B a frame.

**Command:** run it in the background, 15 runs:

    cd /Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/probes/harness; pmset displaysleepnow; caffeinate -i sh phase_b.sh ../phase_b.out 3; caffeinate -u -t 2

## 8. Handed on

- Phase B.
- The spec passages and the log entry, which are yours. Two facts they need:
  - The late discard waits as its own function.
  - The masked waits are sound because the count is per task; the busy span's real guard is that it holds no safepoint.
- The forced-interrupt hazard below. It is unruled.
- Optional: the door test's kill of `door_tries` still depends on a 0.2 s window. I did not check whether `init!` can be driven by the same `@async`-and-yield pattern, since it may yield inside before its wait.

## 9. Found beside the increment

- **New with this increment:** a forced interrupt (repeated Ctrl-C) can land inside a busy span and leave the word busy for good.
  - After that, a door's `_empty_cell!`, every stager and `pending` on that cell wait forever, and the drain skips that writer for the rest of the process.
  - The CAS merge before it held nothing. The window is a copy long, and no mask can close it.
- **`pending` with nothing pending** now allocates 32–48 B (section 4).
- **`map_input`'s generator** (`src/bindings.jl:104`) closes over `K`, the field names. It compiles once per field count, not per type, so the tip's rule costs little there.
- **`phase_b.sh`'s header** called the baseline "an `@atomic` field under Julia's lock". It is a drain that spins on busy; I corrected the header.
- **The predecessor's four still stand.** My edits did not touch them, and I did not re-measure them:
  - the boxed `frame` past 511 in `_replay_drain!`'s dynamic call;
  - the 300-pair stage that is quadratic in its face lookups;
  - `_replay_writer`'s unused staging cell;
  - `step!(sim)`'s 336 B.
