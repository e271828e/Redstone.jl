# Prototype D: B, C and A combined in `wt_combined`

Patch: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/patches/d_combined.patch`. It covers 20 files, +1230 −234, and was written with `git -C wt_combined diff`. Nothing is staged or committed. Probes and their raw outputs are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/probes_d/`: `alloc.jl`, `alloc*.txt`, `race_logged.jl`, `race.txt`, `race_logged.txt` and `smoke.txt`.

**The aim is met. Verified by running:** a paced deviceless 10240-cell run at 1 kHz with the whole table logged under a finite `log_max` allocates 0 B per frame. The harness gives `B_per_frame=0` with `gcs=0` at `log_max=65536`. The probe gives 688 B per whole `run!` at `log_max=4096`, all of it set-up and tail. The full gate passes: 13471 assertions, 0 failed.

## 1. What merged cleanly and what I decided

Method: a three-way `git merge-file` per file. The base was `327a54d9`, "ours" the tree as it stood and "theirs" the sibling worktree, which I checked byte-identical to its patch. C went first, then A.

**Merged with no conflict:**
- From C: `devices.jl`, `roster.jl`, `store.jl`, the `diagnostics.jl` reason, and the tests `test_devices`, `test_diagnostics` and `test_stepper`.
- From C, the parts of `dataplane.jl` outside the log: mutable `Snapshot`, `copy`, `HazardSlot`, `hold_latest!`, `free_snapshot!`, `_named`.
- All of A's 10 files.

**Conflicts:** 6 hunks in `dataplane.jl`, all inside the log section, and 3 in `sim.jl`: the constructor, `publish!` and `logged`.

Decisions:
1. **The log section is B's, verbatim.** I diffed it against `wt_flat_log` and it is identical. That drops everything of C's that existed only so the log could hold a snapshot:
   - `_logged_copy!`;
   - the owned copies of `first` and of the retained middle;
   - `SnapshotLog.snaps`;
   - C's `logged`, which appended `latest(sim)` as the terminal endpoint.
   
   `logged` is B's `_logged`, which builds snapshots on call. `_rebuild_snapshot` now passes `pooled = false, copied = nothing` to the mutable struct, so every rebuilt snapshot is owned.
2. **What `copied` is still for.** It is now only `latest(sim)`'s cache: the first `latest(sim)` to find a pooled record copies it there, and `publish!` clears it when the record is recycled. It keeps C's contract that two `latest(sim)` calls with no publication between return the same owned object, and the table is copied once per new boundary however many callers poll. Identity tests depend on it: `test_lifecycle` 66 and 145, `test_conditions` 283, `test_linearize` 374 and `test_devices`' lease testset. I rewrote the comment above `Snapshot` to say this.
3. **The order inside `publish!`.** It now runs: pick a free record, rewrite it, clear `copied`, `boundary += 1`, SC store of `latest`, then `log!(run.log, snapshot)`, then the counter. That is B's and the baseline's order, with the log behind the store. C had moved the log ahead of the store only so that its owned copy existed before any reader could reach the record. B's log holds nothing, and the loop never rewrites the record `latest` names, so reading it after the store is safe. B's reload of `latest` to pass a box is gone: the record is already a heap object, so the call boxes nothing. I updated the docstrings of `publish!` and `log!`.
4. **The terminal endpoint.** `logged(sim)[end]` is a snapshot rebuilt from the log's `last` row, with `pooled == false`. It equals `latest(sim)` in t, frame, boundary, table cells, build (`===`), writers (`==`) and pacer (`===`), but it is not the same object. `latest(sim)` is the owned copy cached on the pooled record. B's form of `test_log`'s full-density testset already asserts exactly this and passes unchanged. `test_lifecycle` 564 and `test_trace` 1794 compare by value, as B wrote them.
5. **A is off by default.** `_collection_policy()` now defaults to `"off"`, so `REDSTONE_GC_PACING=schedule` or `gate` adds A, and the variable is read when each run builds its `Pacer`. Under `off`, `collect_young!` and `close_gate!` return at once, and `open_gate!` does nothing. Three of A's tests depended on the old default being `gate`. I wrapped each in `withenv("REDSTONE_GC_PACING" => "gate")`:
   - `test_devices`: "a paced frame holds collection off…";
   - `test_devices`: "a paced run ends with collection on…";
   - `test_failures`: "an interrupt inside a gated paced frame…".
   
   A's unit tests already construct `Pacer(:schedule)` or `Pacer(:gate)` explicitly.
6. **A's wider record goes through B's log.** `StatusRow` stores the whole `PacerStatus`, which now has 13 bits fields. I added a `test_log` testset: a run under `schedule`, `pace = 10`, `log_max = 4`. It checks that `logged(sim)[end].status.pacer === latest(sim).status.pacer`, that `waits > 0`, and that `waits` is monotone across rows. It passes.
7. **Tests where the two prototypes met:**
   - `test_log`'s allocation test. C's form ("one owned copy per retained boundary") is wrong under B. The combined form is "the log allocates nothing, and publication nothing per frame": `unlogged_bytes < 1000` from C, and `logged_bytes == unlogged_bytes` from B.
   - `test_localization` "gate 3" pinned the old cost: `frame! == 2 * publish_bytes` read `0 == 2368`. C never ran this file. The 2368 bytes were the pool's first growth. I fixed it as C fixed `test_stepper`: warm one `publish!`, then assert `publish!` allocates 0 and the localizing `frame!` allocates 0. The quiet half still holds as written (0 == 0), though its comment about a "carve-out" is stale.

## 2. Smoke runs: bytes per frame and collections

The harness ran unchanged (`PG/harness/rt.sh`), 10 s, 10240 cells, 1 kHz. Full lines are in `probes_d/smoke.txt`.

| command | B_per_frame | gcs | full | pause_max_ms | heap_mb |
|---|---|---|---|---|---|
| `rt.sh wt_combined cells=10240 hz=1000 seconds=10 device=none log=on label=comb` | **0** | **0** | 0 | – | 5223 |
| `rt.sh wt_combined cells=10240 hz=1000 seconds=10 device=gui log=small label=comb` | 638 | 0 | 0 | – | 428 |
| `REDSTONE_GC_PACING=gate rt.sh wt_combined … device=gui+churn log=small label=comb_gate` | 33509 | 121 | 0 | 0.250 | 425 |

The baseline for comparison, from common.md's 30 s table:
- `gui`, `log=on`: 100077 B per frame, 4 full collections.
- `gui`, `log=small`: 100094 B per frame, 5 full collections.

In the combined tree no smoke run took a full collection. The 638 B per frame is the GUI stand-in's JSON. The 33.5 kB per frame is the churn device's 20 MB/s plus the GUI. As instructed, I did not read lateness.

## 3. Tests

All test runs used the gate's flags: `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl …`.

- **Routed files, together:** the union of the three reports' lists, 22 files (`dataplane roster bindings devices trace lifecycle log show diagnostics readers adaptive failures discrete localization stepper lattices precompile store linearize conditions events continuous`). Result: 5996 assertions, 5995 passed, 1 failed. The failure was `test_localization.jl:322`, fixed as in decision 7. I did not rerun the routed set after that fix; the full gate covers it.
- **Full gate, once, on the final tree:** `Redstone: 13471 assertions, 13471 passed, 0 failed, 0 errored, 0 broken, in 37 files and 269.4 s`. The patch was written after the gate, with no source edit between.
- **Examples:** `julia --project=examples -e 'using Pkg; Pkg.test()'` gave `Longitudinal | 344 344`, passed. `examples/` resolves Redstone through `path = ".."`, so it ran against this tree.
- **C's race probe, sound mode:** `julia -t auto --startup-file=no --project=wt_combined/test probes_c/race.jl wt_combined 60`.
  - 60000 frames, pool 6, slots 5.
  - Checkers (takes / torn / moved): 58724/0/0, 681221/0/0, 58782/0/0.
  - Inspector: 1136030 takes, 0 bad.
  - The control saw 4156 snapshots change after their lease, and 28214 reads were refused. So the checks still have teeth.
- **A logged variant I added,** `probes_d/race_logged.jl`: the same probe with `log_max = 64`, plus a check that every logged row is whole. All checkers 0 torn and 0 moved, the inspector 0 bad, 66 logged rows with 0 torn, and the terminal row equal to `latest`. This is the one new interaction in the combined tree: the log reads the pooled record after the store.

## 4. What is still allocated per frame in a paced logged run

Command: `julia -t auto --startup-file=no --project=wt_combined/test probes_d/alloc.jl wt_combined 10240 1000 3 4096`. It runs 3000 paced frames, deviceless, whole table at `log_max=4096`, and attributes every allocation with `Profile.Allocs` at sample rate 1.

- **Per frame: nothing.**
  - Policy `off`: 688 B per whole `run!` with the log off and with the whole table logged.
  - Policy `schedule` or `gate`: 720 B per run.
  - 0 collections with the log on. The log-off runs under `schedule` and `gate` showed 1 collection each, which I did not trace; it is probably the wait collecting garbage left from set-up.
- **Who allocates the 688 B,** once per run, never per frame:
  - the `Pacer` and its 8-slot pause ring (176 + 96 + 32 B);
  - the roster copies in `_run_body!` (2 × 32 B);
  - `_ignored_requests`' vectors;
  - `_spawn!`'s `Vector{Task}`;
  - the `TerminationRecord`;
  - `_sweep_tail!`'s residue vector;
  - the call's own keyword tuple and dispatch.

What still allocates per frame, read from the code but not measured here:
- **Devices.** `latest(handle)` allocates nothing, but a device's own work does. In the smokes that is the GUI stand-in's JSON and the churn device.
- **A frame whose drain took a diagnostic.** `_writer_status` allocates `recent` vectors, and B's `noisy` entry allocates one vector per noisy row.
- **An unbounded log** (`log_max = Inf`) adds a 64 MiB page per page-full of rows.
- **A device attached past the door** widens every page's writer matrix once per growth.
- **Pool growth.** The pool grows by one table the first time each reader's take pins a record, never in a steady run.
- **`latest(sim)` beside a running loop** copies the table once per new boundary it sees, about 84 kB at 10240 cells.

## 5. Hazards, and what I did not check

The prototypes' hazards carry over unchanged:
- **B:** `log_max + 2` rows reserved at each door and counted as live heap. That is `heap_mb=5223` at the default bound, and the reservation stretches the collector's young interval. Calling `logged` copies the whole table out of the log.
- **C:** lent snapshots and the new `:released_snapshot` refusal; one pinned table per wedged or dead handle; slots never pruned after detach; `Snapshot` now mutable; SC atomics argued, not proven.
- **A, when switched on:** a process-wide hold on collection and the loop task pinned to its thread during each frame. Its policy is now opt-in, so the default tree runs B and C alone.

Specific to the combination:
- **The log reads the pooled record after the store of `latest`.** It is safe because only the loop rewrites records, and never the one `latest` names. This rests on reasoning, plus the logged race probe above.
- **`copied` is written by `latest(sim)`'s caller task and cleared by the loop.** The clear happens only on a record no slot names, and `latest(sim)` holds the inspection slot for its whole call. The reasoning is the same as C's.
- **Stale docstrings,** none of them fixed:
  - the `log` keyword on the four doors;
  - `signal(snapshot)` and `gather(snapshot)` ("nothing in a published snapshot is written again");
  - `logged`, `Series`, `SnapshotLog`;
  - `run!`'s pacer prose;
  - the quiet half of `test_localization` gate 3.
- **Not checked:** lateness (left to your serial runs); 250 Hz; `busy=0.8`; Linux; an unbounded log in a paced run; C's race probe under `REDSTONE_GC_PACING=gate`; and the baseline's gate assertion count, so I cannot state the net change in assertions.
- `design/` is untouched. The harness ran unchanged; nothing forced a change.
