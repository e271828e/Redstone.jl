# Prototype A: the pacer owns collection. Report

## 1. Verdict

It works as a mechanism. With the gate on, no collection ran while a frame computed in any measured run (`in_frame=0` in every row). The wait's scheduled young collection takes almost every collection when the slack holds a young pause, and every exit path leaves collection on. What it buys on a quiet machine is modest: the untouched tree already meets the 200 µs target at busy 0.5. At busy 0.8 no variant helps, because a young pause (0.15–0.3 ms measured from the loop) is as long as the ~175 µs slack. What the gate buys is placement: a collection never lands mid-frame, it starts at the head of the slack. The costs:
- 2–2.5× more young collections (about 1% of a core at 1 kHz).
- The loop's task is pinned to its thread while each frame computes.
- A process-wide hold on collection for the busy fraction of every frame, which silently turns other code's explicit `GC.gc()` into a no-op.
- More full sweeps when the log is on.

## 2. What I built, per file

Patch: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/patches/a_gc_pacing.patch` (10 files, +286 −14).

- **`src/control.jl`**
  - `Pacer` gains:
    - `policy`, read once per run from `ENV["REDSTONE_GC_PACING"]` (`off`, `schedule`, `gate`, `gate_only`; default `gate`). This is the prototype's switch.
    - The counters `collections`, `collected`, `longest_pause`, `forced`, `frame_collections`.
    - An 8-slot ring of young pauses with its slot index, `total_bytes`, `gated`, `was_sticky`, `frame_pauses`.
  - `COLLECT_INTERVAL` is Julia's own `default_collect_interval` from `gc-stock.c`: 45.9 MB on 64-bit. `COLLECT_AT = COLLECT_INTERVAL ÷ 16` (2.87 MB) is half the collector's minimum interval between automatic collections. `_collect_ceiling() = max(4·COLLECT_INTERVAL, ccall(:jl_gc_live_bytes))`.
  - `collect_young!(pacer, deadline, now)` is called in `wait_deadline!` before the coarse sleep. It collects when both hold:
    - pending bytes plus 2× the bytes of the last frame interval reach `COLLECT_AT`;
    - `deadline − now ≥ 1.25 ×` the longest of the last 8 young pauses.
  - `collect_timed!` runs `GC.gc(false)`, times it and counts it only if it actually ran (pause count moved). A pause that came out full is kept out of the estimate.
  - `close_gate!(pacer)` runs after the wait, inside the mask. It reads the pause count, and under `:gate`:
    - if pending is at or past the ceiling, it collects at the frame top (`forced += 1`). If that `GC.gc` cannot run because another holder has collection off, the frame runs ungated.
    - otherwise it saves `task.sticky`, sets `sticky = true`, then `GC.enable(false)`.
  - `open_gate!(pacer)` is idempotent:
    - it counts the collections seen during the frame;
    - if gated, it notes whether the collector's trigger fired while gated (`gc_num().deferred_alloc > 0`), then `GC.enable(true)` and restores `sticky`;
    - under `:gate`, if the trigger fired, it collects at once (counted as scheduled), at the head of the slack.
- **`src/sim.jl`**
  - `_advance!`: `close_gate!` right after `Base.sigatomic_begin()`. `open_gate!` before `sigatomic_end()` on the normal path and in the failed frame's catch.
  - `_run_body!`: `open_gate!(pacer)` at the head of the inner `finally` and again in the outer masked `finally`, as safety nets. `step!` passes no pacer and is untouched.
- **`src/dataplane.jl`**: `PacerStatus` gains `collections`, `collected`, `longest_pause`, `forced`, `frame_collections` (still isbits). The docstring is updated.
- **`src/show.jl`**: the pacer line also prints `N collections, X s collected, longest Y s, N forced, N in frames`.
- **Tests**
  - `test/imports.jl`: imports `COLLECT_AT`, `_collect_ceiling`, `close_gate!`, `collect_young!`, `open_gate!`.
  - `test/utils.jl`: `gc_disable_count()`, which wraps `jl_get_gc_disable_counter`.
  - `test/test_devices.jl`: the zero-argument fixture `CollectionAsker`, whose RHS calls `GC.gc(false)` and counts whether it ran. It joins the Dual sweep as a covered fixture, so the pinned skipped count is unchanged. Also four testsets:
    - the wait's collection, driven directly against a deadline one second away;
    - the ceiling, both branches;
    - a paced frame holds collection off while an unpaced one does not;
    - every exit leaves collection on with stickiness restored: `t_end`, a model stop request, a failing frame, and `stop!` on a spawned task.
  - `test/test_failures.jl`: one testset for a paced run hit by a real SIGINT mid-frame, plain and with a frame that also throws.
  - `test_dataplane.jl` and `test_show.jl`: the positional `PacerStatus` literals and the expected pacer lines are extended. The new contract makes their old form wrong.
- Docstrings: `PacerStatus`'s is updated. `run!`'s and the spec-facing docs are stale on purpose.

Outside the tree, under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/`:
- `harness_a/`: a copy of the harness. `rt.jl` adds `sched sched_ms sched_max_ms forced in_frame wait_avg_us policy` when the tree's record has the fields, so it still runs on the baseline tree. Also `matrix_a.sh` and `table_a.py`.
- `probes_a/`: the probes and their outputs.
- `results_a/`: `matrix.txt` (the quiet run, base/schedule/gate) and `matrix_run1.txt` (a loaded run, which includes `gate_only`).

## 3. What changes for a user

- A paced `run!`/`replay!` now collects young in its waits. `step!` and unpaced runs (`pace = Inf`) collect exactly as before. Trajectories are untouched, since collection is outside the semantics; the paced-equals-unpaced bit-identity test passes.
- Under the gate, from the end of the wait to the frame's last publication:
  - collection is off for the whole process;
  - a collection any task triggers is deferred and then run at the frame's end;
  - an explicit `GC.gc()` from any task returns without collecting, and says nothing.
- The loop's task has `sticky = true` during each frame. This contradicts §12.2's "there is no pinning and there are no sticky tasks".
- `latest(sim).status.pacer` carries the five new fields. `frame_collections` lags one frame, because the frame's last publication copies the record before `open_gate!` counts.

## 4. Measurements

Quiet machine (load ~2–3, no other Julia running), 10 s a run, 10240 cells, `log=off` unless noted, 10 threads and 10 GC threads.

Commands:
- Baseline: `PG/harness_a/rt.sh /Users/miguel/.julia/dev/Redstone.jl cells=10240 seconds=10 hz=H device=D log=L busy=B churn_mb=C`
- Variants: `REDSTONE_GC_PACING=P PG/harness_a/rt.sh PG/wt_gc_pacing <same keys>`
- All rows: `POLICIES="schedule gate" PG/harness_a/matrix_a.sh PG/results_a/matrix.txt`

`sched` is the collections the pacer ran. `in_frame` is the collections that ran while a frame computed.

| hz device busy churn | variant | B/frame | gcs | full | p999 µs | max µs | >tol | overruns | reanch | pause_max ms | sched | in_frame |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1000 gui+churn 0.5 c20 | base | 132767 | 202 | 0 | 28.3 | 37.9 | 0 | 0 | 0 | 0.29 | – | – |
| | schedule | 133244 | 499 | 0 | 29.9 | 80.6 | 0 | 0 | 0 | 0.24 | 499 | 0 |
| | gate | 133244 | 499 | 0 | 30.2 | 39.3 | 0 | 0 | 0 | 0.24 | 499 | 0 |
| 1000 gui+churn 0.8 c20 | base | 133196 | 205 | 0 | 85.5 | 117.5 | 0 | 18 | 0 | 0.25 | – | – |
| | schedule | 133244 | 205 | 0 | 83.2 | 202.6 | 1 | 27 | 0 | 0.24 | 1 | 141 |
| | gate | 133244 | 86 | 0 | 69.8 | 230.7 | 1 | 38 | 0 | 0.29 | 84 | 0 |
| 1000 gui+churn 0.5 c100 | base | 165528 | 242 | 0 | 37.5 | 98.0 | 0 | 0 | 0 | 0.31 | – | – |
| | schedule (2 repeats) | ~165600 | 625/624 | 0 | 34.9/31.3 | 49.6/44.7 | 0 | 0 | 0 | 0.28 | 625 | 0 |
| | gate | 166044 | 625 | 0 | 25.9 | 45.1 | 0 | 0 | 0 | 0.29 | 625 | 0 |
| 1000 gui+churn 0.8 c100 | base | 165857 | 247 | 0 | 112.8 | 271.6 | 1 | 18 | 0 | 0.26 | – | – |
| | schedule | 166018 | 247 | 0 | 103.2 | 181.6 | 0 | 33 | 0 | 0.33 | 1 | 150 |
| | gate | 166054 | 37 | 0 | 137.2 | 281.3 | 3 | 36 | 0 | 0.43 | 37 | 0 |
| 250 gui+churn 0.5 c20 | base | 167466 | 59 | 0 | 88.0 | 121.4 | 0 | 0 | 0 | 0.44 | – | – |
| | schedule | 167514 | 157 | 0 | 168.8 | 186.8 | 0 | 0 | 0 | 0.31 | 157 | 0 |
| | gate | 167514 | 157 | 0 | 174.7 | 199.5 | 0 | 0 | 0 | 0.34 | 157 | 0 |
| 250 gui+churn 0.8 c20 | base | 167466 | 59 | 0 | 146.2 | 150.2 | 0 | 0 | 0 | 0.55 | – | – |
| | schedule | 167514 | 157 | 0 | 112.5 | 139.2 | 0 | 0 | 0 | 0.32 | 157 | 0 |
| | gate | 167514 | 21 | 0 | 245.0 | 459.2 | 8 | 0 | 0 | 0.60 | 21 | 0 |
| 250 gui+churn 0.5 c100 | base | 233066 | 88 | 0 | 125.3 | 156.0 | 0 | 0 | 0 | 0.38 | – | – |
| | schedule | 233114 | 227 | 0 | 88.3 | 122.0 | 0 | 0 | 0 | 0.27 | 227 | 0 |
| | gate | 233114 | 227 | 0 | 139.6 | 222.3 | 1 | 0 | 0 | 0.25 | 227 | 0 |
| 250 gui+churn 0.8 c100 | base | 233066 | 88 | 0 | 119.6 | 152.3 | 0 | 0 | 0 | 0.58 | – | – |
| | schedule | 233114 | 227 | 0 | 179.7 | 187.4 | 0 | 0 | 0 | 0.26 | 227 | 0 |
| | gate | 233115 | 227 | 0 | 143.9 | 153.1 | 0 | 0 | 0 | 0.27 | 227 | 0 |
| 1000 none 0.5 | base | 99184 | 157 | 0 | 23.8 | 31.0 | 0 | 0 | 0 | 0.29 | – | – |
| | schedule | 99232 | 370 | 0 | 27.5 | 68.8 | 0 | 0 | 0 | 0.21 | 370 | 0 |
| | gate | 99232 | 370 | 0 | 22.2 | 30.9 | 0 | 0 | 0 | 0.20 | 370 | 0 |
| 1000 gui log=small 0.5 | base | 100092 | 21 | 3 | 800.6 | 12474 | 14 | 7 | 3 | 12.91 | – | – |
| | schedule | 100136 | 48 | 5 | 1698 | 12631 | 26 | 13 | 5 | 13.09 | 27 (max 9.96 ms) | 21 |
| | gate | 100137 | 66 | 7 | 1840 | 11512 | 29 | 16 | 7 | 10.55 | 59 (max 10.58 ms) | 0 |
| 250 gui log=small 0.5 | base | 101752 | 4 | 1 | 4851 | 8828 | 6 | 2 | 0 | 10.72 | – | – |
| | schedule | 101541 | 17 | 2 | 7435 | 9412 | 12 | 3 | 0 | 11.26 | 12 (max 9.89) | 5 |
| | gate | 101765 | 56 | 4 | 8241 | 10246 | 21 | 4 | 0 | 10.27 | 52 (max 10.18) | 0 |

Mean wait (the slack, from `wait_avg_us`) is about 490 µs at 1 kHz busy 0.5 and about 175 µs at busy 0.8. At 250 Hz it is about 1950 µs at busy 0.5 and 750–850 µs at busy 0.8.

The first matrix (`results_a/matrix_run1.txt`) ran at load 5–10, with other agents' test suites holding six cores, so its lateness is noise. Its exact counts show `gate_only`, the gate without the schedule:
- With `device=none`: 6 collections, 3 of them `forced` by the ceiling, pause 0.87–1.22 ms. With only the loop allocating, nobody allocates while the gate is open, so garbage piles up to the ceiling.
- With devices: `in_frame=0`, 204–233 collections started at random points in the slack.

## 5. Tests run

All under the gate's flags (`JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl …`):
- `devices failures dataplane show lifecycle`: 1452 of 1453. The one failure was my own ceiling test, which exposed a bug: `Base.gc_live_bytes()` includes the pending bytes, so the ceiling could never be met. I fixed it to use `jl_gc_live_bytes`.
- Then `devices` 356/356, `trace log roster bindings` 879/879, and, after the last `open_gate!` change, `devices failures` 693/693.

`src/sim.jl`'s row in `code_rules.md` says "all of it". Per the brief I did not run the full gate. `descriptor`, `precompile`, `executor` and the rest were not run.

## 6. Report in particular

**Probe 1: `GC.enable` on 1.13.5.** Read from `src/gc-common.c` at the `v1.13.5` tag (`jl_gc_enable`), then confirmed by experiment (`probes_a/p1_enable.jl`).
- The switch is a per-thread flag (`ptls->disable_gc`, read off `jl_current_task->ptls`) behind a process-wide counter (`jl_gc_disable_counter`). Disabled on thread A, a `GC.gc` from thread B collected nothing.
- The counter counts threads, not calls: disabling twice on one thread adds 1. With two threads disabled, enabling one leaves collection off.
- Enabling on the wrong thread leaks. Disable on A then enable on B leaves the counter at 1 and every collection skipped, explicit `GC.gc` included, until something on A enables.
- A real migration was shown 5 times in 5 trials: a non-sticky `@spawn` task disables, sleeps while a sticky spinner holds its thread, and wakes on threads 4, 6, 8, 10 and 2. Each time the leak followed.
- Setting `current_task().sticky = true` on a running task kept it on its thread through 2000 yields and 50 sleeps. Base's `enq_work` does the same.
- While disabled, the collector's trigger moves the bytes into `deferred_alloc`. The first allocation after enabling collects.
- Cost: a close/open pair is 4.9 ns. `Base.gc_num()` is 42 ns. Both allocate 0 B.
- The task that calls `run!`: the root task is sticky; a `Threads.@spawn` task is not.
- Yield points between the wait's end and the frame's last publication:
  - `publish!`'s `lock(control.wake)` once per publication;
  - `_status`'s `@lock control.wake` once per rostered device per publication;
  - a contended `ReentrantLock` calls `Base.yield()` on its first spin (`base/lock.jl` 194–240), and device handles contend on the same lock;
  - any user stage that does I/O or logging.

  Hence the pin.

**Probe 2: young collection cost** (`probes_a/p2_young.jl`, `.out`; frames by `step!`).
- `GC.gc(false)` takes 0.09 ms whether it collects every frame (81 kB pending), every 10 frames (810 kB) or every 100 frames (8 MB). The cost is flat in garbage.
- It is unchanged with a 512 MB flat array live. It is 0.19 ms with 256 MB of small old objects live, so it grows with the count of old objects.
- Measured from the paced loop with devices and 10 GC threads it is 0.15–0.3 ms.
- With the log off, no automatic collection fires between scheduled ones at every 1, 10 or 100 frames.
- A requested young collection does run a full sweep when the collector has already set `next_sweep_full` (`gc-stock.c`: `sweep_full = next_sweep_full`). Every full sweep with the log on happened inside a scheduled `GC.gc(false)`, at 10–15 ms.
- A young collection every frame costs about 14% of the loop's time with the log on. Hence the threshold.

**Probe 3: what makes collections full under the log** (`probes_a/p3_full.jl`, `.out`; 8000 frames).
- `Base.full_sweep_reasons()` names `LARGE_PROMOTION_RATE` (old_ratio > 0.15), plus `LARGE_HEAP_GROWTH`. Retained snapshots are promoted.
- With the log on (nothing thinned yet), full sweeps reclaim nothing: the heap is 650 MB with or without them.
- Scheduling makes more of them. With the log on: none scheduled gives 2 full, every 100 frames 9, every 10 frames 13, every frame 14. With `log_max=4096`: 2, 8, 12, 13.
- The exported but undocumented `jl_gc_enable_auto_full_collection(0)` stops all of them (0 full). With the log on, memory is unchanged. With `log_max=4096` the heap grows (535 MB against 362–422 MB), since thinned snapshots die old. I did not use it.

**Probe 4: safepoints** (`probes_a/p4_safepoint.jl`, `p4b_frame_safepoint.jl`; run twice).
- No back-edge safepoint. A call-free 40 ms loop held a collection for 31–35 ms, and so did a loop of `time_ns` ccalls (35–36 ms).
- A loop calling a `@noinline` Julia function reached one in 0.05 ms, as did 400 calls of a 100 µs tight body (0.09–0.14 ms) and an explicit `GC.safepoint()` (0.06–0.07 ms).
- A real frame of the harness model (20 µs, no burn) reached one in 1.3–5.5 µs.
- So `safepoint=on` is closer to a real model. `safepoint=off` models a long inlined kernel or a long ccall (BLAS, C), which holds every thread for its length.

**Which variant I recommend.** Gate plus schedule, if anything lands.
- The schedule alone leaves 141–150 collections per 10 s inside frames once the slack is short, and leaves another task's collections inside frames.
- The gate alone piles garbage up to the ceiling when only the loop allocates.
- The gate with the schedule, plus collecting at the gate's opening when the trigger fired while gated, put every collection at the head of the slack.

The schedule alone costs only extra collections and changes no contract. But its benefit on a quiet machine is nil: at busy 0.5 the base meets the target anyway, and at busy 0.8 it cannot fit a pause into the slack (`sched=1`). The honest finding is that a young pause of 0.15–0.3 ms is about the 200 µs tolerance. Neither variant removes it; the gate only decides where it lands. The baseline's multi-millisecond lateness came from machine stalls and from the log's full sweeps, and neither variant touches those.

**Other runs in the same process** (`probes_a/p5_two_runs.jl`, `.out`). Two paced 1 kHz runs on spawned tasks, a 20 MB/s churn device, and a bystander calling `GC.gc(false)` 200 times over 5 s.
- `off`: all 200 bystander calls collected.
- `schedule`: all 200 collected, and 87–108 collections landed inside each run's frames.
- `gate`: `in_frame=0` for both runs, but only 128 of 200 bystander calls collected at busy 0.4 and 101 of 200 at busy 0.6; the rest returned silently. Nothing was forced, the heap stayed at 23–30 MB, and the disable count was 0 at the end.

In general:
- **Schedule:** its stop-the-world collections hit unpaced runs, a REPL, or another paced run mid-frame, 2–2.5× as often as the collector alone would.
- **Gate:** for the busy fraction of each frame, every allocation in the process defers its collection and every explicit `GC.gc` is a no-op. Two gating runs collect only when both gates are open; the ceiling bounds the worst case, by one run's frame going ungated. A frame that stalls (a debugger, a blocking stage) keeps collection off for the whole process for the stall's length, with no in-frame ceiling. A device at 100 MB/s during a 10 s stall grows the heap by 1 GB.

**What the spec would have to say:**
- §9.8: the scheduled collection becomes normative. A paced run collects young at the head of a wait when the bytes since the last collection reach about half the collector's minimum interval and the slack covers 1.25× the recent young pauses. Under the gate, collection is held off from the wait's end to the frame's last publication; a collection asked for meanwhile runs at the frame's end, and one past the ceiling (four collector intervals or the live heap) runs at the frame top. Say that "young" is the collector's to keep: one it has marked full runs full.
- §10.7: the record carries `collections`, `collected`, `longest_pause`, `forced`, `frame_collections`. A collection in the wait is wall time like any other, and lateness from it is debt.
- §12.2: an exception to "no pinning, no sticky tasks". The loop's task is sticky while a paced frame computes, because the collector's switch is per thread. A paced run holds collection off process-wide for its busy fraction, and an explicit `GC.gc` from another task in that span collects nothing.

## 7. Hazards and what I did not check

- Lateness figures are from one run each on a machine shared with other agents. The quiet matrix's p999 values are indicative only, and several 250 Hz rows differ from base by amounts I would not trust without repeats. Counts and bytes are exact.
- A forced SIGINT (repeated Ctrl-C) landing between `close_gate!` returning and the `try`, or inside `open_gate!`, is covered only by the two `finally` safety nets, which run on the same task. Not tested.
- A stage body that calls `@async` while gated: Base sets the task sticky for good (issue #41324), and `open_gate!` then restores the old `false`, undoing Base's pin.
- `collect_timed!` runs finalizers on the loop's task inside the wait.
- `COLLECT_INTERVAL` copies a constant internal to `gc-stock.c`. The trigger rule (`heap_size ≥ heap_target`, MemBalancer) is internal too. `jl_get_gc_disable_counter` (used only in tests) and `jl_gc_live_bytes` are exported C symbols, not public Julia API. All could move in any minor release.
- Untested here: Linux; the MMTk GC build, where `GC.enable` semantics may differ; `--gcthreads` variations; hardware with long ccalls in stages; `replay!` paced (it shares `_run_body!`, so it is covered by construction only).
- Docstrings of `run!` and the pacer prose are stale. The `pending.md` deviation entry is not written (`design/` untouched, as instructed).

## 8. What landing it would take

- **Code:** about 120 lines in `control.jl`, 5 lines in `sim.jl`, the record's 5 fields in `dataplane.jl`, and the show line. Drop the ENV switch and keep one policy; the measurement-only `gate_only` goes. About 130 lines of tests. One inspector check is needed: `PacerStatus` gains fields, so the descriptor or inspector may need a minor bump if it reads the record (not checked).
- **Rulings for the user:**
  1. Whether a soft-RT run may pin the loop's task, against §12.2 and D-027's "no sticky tasks".
  2. Whether a paced run may hold collection off process-wide, silencing other code's `GC.gc()`, or only schedule, which changes no contract but buys little.
  3. Whether to depend on Julia GC internals: the interval constant, `deferred_alloc` as the trigger-fired signal, and possibly `jl_gc_enable_auto_full_collection` for the log's full sweeps.
  4. Whether the fields become part of D-269's record. Where the ruling lands: a log entry beside D-269 and §9.8's "scheduled `GC.gc(false)`" sentence rewritten.

No knob is needed: the threshold and ceiling derive from the collector's own interval, and the slack rule from pauses the pacer measured.
