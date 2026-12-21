## 1. Worktree and verdicts

The worktree is `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/wt`. It is detached at 3affcfbb and the increment is its uncommitted diff: 10 files, +414 −88. I committed nothing and did not rebase.

- **Gate:** 13785/13785 assertions in 37 files (`probes/gate.out`).
- **Examples:** Longitudinal 344/344 (`probes/examples.out`).
- **Caveat:** both of those ran before my last two test edits (a new fresh-batch testset, and the concurrency test rebuilt). After those edits only `test_dataplane` was rerun: 130/130 at `-t auto` and 130/130 at `-t 1`. The gate on the final tree is still owed.

Every path below is under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/`. The notes are `notes_prototype.md` there, and they hold every path a successor needs.

## 2. The shape built, per file

**src/dataplane.jl**
- `StagingCell{B}` now holds `@atomic state::UInt8` (CELL_EMPTY, CELL_PENDING, CELL_BUSY) and the batch `batch::B` inline.
- Every taker reaches the word and the batch through the cell's address (`_cell_address`) using pointer atomics. One set of helpers serves all takers:
  - `_try_pending!`: one CAS from pending to busy.
  - `_wait_pending!`: waits out busy, then takes pending; returns false on an empty cell.
  - `_wait_busy!`: the stager's take from empty or pending.
  - `_leave!`: a release store.
  - `_held_batch`: copies the batch with `unsafe_load` before the leave.
- The shim is `stage_writes!(@nospecialize writer, writes, claimed_by, diag_cell, device, layout)`.
  - It specializes on the pairs' types alone, never on the writer.
  - `_typed_positions` (generated through `_unrolled_tuple`) gives each pair's position, or 0 when the face is off the surface or the value is not of the face's declared type.
  - If every position is positive, `_merge_cell!` stores each value with a typed `unsafe_store!` at the byte offset Julia's layout gives. The offsets are read off the cell's runtime type (`_batch_layout`, `_value_offsets`). The merge then sets the mask bytes and leaves the cell pending.
  - A stage into an empty cell first clears the stale mask with `memset`.
  - `_merge_cell!` runs inside `sigatomic_begin`/`sigatomic_end`.
  - Any other call goes to `@noinline _stage_findings!`. That is the old `_normalize` logic with every diagnostic site, D-492's whole-call refusal and D-494's order unchanged. It converts before the take, then re-enters `_merge_cell!` dynamically with the converted pairs.
- `_drain!` tries pending to busy. On failure it returns false and leaves the batch for the next frame top. On success it copies, leaves empty, then records and applies.
- `_normalize`, `_merge` and `stage_batch!` are removed. `Writer` keeps its fields.

**src/devices.jl**
- `stage!(handle, writes::Vararg{Pair,N}) where {N}` calls `stage_writes!`.
- `pending` calls `_pending_slot`, which waits out busy and copies one slot's bytes while it holds the word. It rebuilds the value after the leave through trace.jl's `_loaded`.
- Docstrings: `stage!` gains the frame-top skip and the budget sentence; `pending` gains that a read waits out a stage and can make a frame top skip.

**src/sim.jl**
- The door's `_reset_periphery!` empties each cell through a new `_empty_cell!` (wait, then leave empty).
- `stage!(sim, …)` calls the same shim under the roster's lock.
- `_discard_staged!(take, writer, cell, frame)`: replay's frame top passes `_try_pending!`, the late discard passes `_wait_pending!`. The `_replay_drain!` comment and docstring are updated.

**Tests**
- `test/utils.jl` gains `staged_batch(writer)`, which every former `cell.pending` read in the test files now uses.
- `test_dataplane.jl` gains a fixture `MixedSink` (Float64, SVector{3}, Int, Bool; it passes the Dual sweep) and the testsets of section 5. One existing testset name dropped the word CAS.
- `test_trace.jl` gains the replay skip test, with `release_held`/`release_model`.

**Rebase onto ec118d9d**
- I did not change `_discard_staged!`'s name, but I did change its arguments: it now takes `take` first. Master's `_precompile_feed` tuple `(typeof(writer), DiagCell, Int)` must become `(typeof(_try_pending!), typeof(writer), DiagCell, Int)`.
- The late discard's `_wait_pending!` variant compiles at the end of the first replaying advance, outside any frame.
- My hunks in master's four files:
  - src/trace.jl: none.
  - src/sim.jl: `_reset_periphery!` plus the new `_empty_cell!`; `stage!(sim, …)`; `_replay_drain!`'s comment, docstring and its two `_discard_staged!` calls; `_discard_staged!` itself; `_discard_late_staging!`'s two calls.
  - test/test_roster.jl: five `cell.pending` reads become `staged_batch` (lines 220, 234, 241, 283, 288). The `specialization_counts` pins are untouched, since `_drain!` was not split and the record's call did not move.
  - test/test_trace.jl: the new block at about line 1242 and one call added in `test_trace()`.

## 3. Figures (phase A)

**Where the 256 B came from** (`probes/base_call.jl` on the old tree): `stage!` was specialized only on its first pair, with the rest left as `Vararg{Pair}`, so the pairs arrived boxed at the dynamic call into `_normalize` through the abstract `handle.writer`.

**Site table** (`probes/stage_sites_new.out`; same model as the lateness report; trace on and off read alike)

| site | before (report 5.6) | now |
|---|---|---|
| `stage!(handle, four pairs)`, into an empty cell or merging | 2115 B a staged frame (1504 B with the trace off) | 0 B |
| a staged frame beyond `step!`'s own 336 B | as above | 0 B |
| an Int staged to a Float64 face | — | 496 B (832 B with the step) |
| a face off the claim | — | 451 B, 15 objects |

**`stage!(sim, …)`** (`probes/harness_alloc.out`): 0 B clean, merging too; 496 B for a value that converts.

**Accepting figure 2's pins** read 0 B. Every drain pin that read zero before still does.

**Coarse single-task times** (`probes/timing_coarse.out`, ns; the least of 20 means)

| writer | stage of | time |
|---|---|---|
| 4 faces | one pair | 76–79 |
| 4 faces | four pairs, into empty or merging | 155–157 |
| 4 faces | one Int to a Float64 face | 796 |
| 300 faces | one pair, the last face | 253–256 |
| 300 faces | all 300 pairs | 54 µs |

- The 300-pair figure is quadratic: `findfirst` is a linear search per pair.
- An empty `drain!` takes 129–133 ns. Four pending adds about 30–60 ns. 300 pending adds about 1.9 µs with the trace on; with it off the figure is lost in the noise.

**Hot-loop count, unpaced** (`probes/hot_count.out`, 10 threads, 200k frames)

| device | stages | frame tops skipped | collections | B a frame |
|---|---|---|---|---|
| stages in a hot loop | 23.2M in 3.9 s | 2607 (1.3%) | 0 | 0 |
| the same, plus four `pending` reads a pass | — | 3603 (1.8%) | 150 | — |

The 150 collections come from `pending`'s own allocation.

**Busy spans' machine code** (`probes/ir_*.ll`): in `_merge_cell!`, `_pending_slot` and `_drain!`, the code between take and leave holds only loads, stores and memset/memcpy/memmove. There is no call, allocation, safepoint or dynamic dispatch.

## 4. Readings

1. **A value that converts.**
   - Taken: outside the budget. It takes the slow path: 496 B and 796 ns against 76 ns. Its first call compiles in 49–70 ms. `convert` runs before the take.
   - Rejected: a typed path. It needs the declared type statically, so the handle's type must carry the writer's (reading 2's cost), plus a union split over the writer's distinct face types per call shape.
   - Probe: `timing_coarse.out`, `first_stage.out`.
   - Hunks under the alternative: `DeviceHandle`'s parameters, `stage!(handle)`, `_typed_position`.

2. **The handle's type.**
   - Measured: the 256 B were the unspecialized Vararg, boxed into a dynamic call.
   - Taken: `Vararg{Pair,N}` plus a writer taken `@nospecialize`, so the call into the shim is static. The handle's type is unchanged.
   - Rejected: D-537's move. A device's `loop` with its primitives compiles in 182.6 ms for the first handle type and 17.9 ms for each further one (`first_loop.out`). Every claim shape would pay that, and the shim would also compile per writer type.
   - Hunks under the alternative: the `DeviceHandle` struct and `attach!`, `check_device`'s handle type, every handle primitive, `stage_writes!`'s signature.

3. **How a stager waits, and how `pending` reads one slot.**
   - Taken: CAS on the word; on busy, `yield()` and retry. The holder never yields, allocates or reaches a safepoint while busy. A waiter's `yield` means a `-t 1` run, or a test holding the word from its own task, cannot deadlock.
   - Rejected: a pure spin with pause and safepoint. It deadlocks whenever the holder is a task on the waiter's thread.
   - `pending` copies only `sizeof(T)` bytes into a buffer allocated before the take, and rebuilds the value after the leave through `_loaded`.
   - Rejected for `pending`: copying the whole batch.
   - Probe: the IR dumps and the `-t 1` run.
   - Beside it: the masked span (`sigatomic`) covers the take, the writes and the leave. It keeps a forced interrupt from leaving the cell busy for good, which would hang every later door. Rejected: no mask.

4. **The first `stage!`'s compile** (`first_stage.out`; fresh process, `--startup-file=no`, the real entry point)

| path, 300 faces | first `stage!` | shim alone | the rest | first four-pair call | first Int |
|---|---|---|---|---|---|
| harness | 152 ms (was 507–535) | 155 ms | 7 ms | 62 ms | 49–70 ms |
| device | 133 ms | 123 ms | 6 ms | — | — |

   - The 300-face figure no longer grows with the writer's width; the shim's compile dominates it.
   - What a door could compile ahead: the one-pair shapes per distinct declared type, with String and Symbol keys. That costs 195–211 ms per door on the first door of a process, and takes the first one-pair `stage!` to 6–7 ms. Any other call shape (four pairs: 58–62 ms) still compiles at its first call, because the shim specializes on the pairs' tuple type.
   - The 4-face figures were not measured: the probe's own final assertion is wrong for n = 2. The fix is in the notes.

5. **Writing a value at a position known only at run time.**
   - Taken: a typed `unsafe_store!` at an offset read off the cell's runtime type through `fieldoffset` and `fieldtype` each call. This is the trace's D-543 mechanism.
   - Rejected: offsets stored in the `Writer`. That is a second home for B's layout. `Int` fields would also box if read off the untyped writer.
   - Rejected: a generated switch over positions, whose compile grows with width.
   - Traps hit and fixed: an `ntuple` closure that captures a type becomes a type per value (96 B); a run-time `fieldcount` allocates 128 B.

6. **Spec sentences contradicted.**
   - Ruling 7 names these: §11.1 8411–8421; §11.4 9185, 9194–9207 and 9391–9393.
   - Beyond them:
     - §9.8 6802 ("four budgets").
     - §11.3 8947–8948 ("CAS merge and the atomicswap drain all stay").
     - §11.4 9181 (the cell as an "atomic holding place").
     - §11.4 9303–9305: untouched positions hold stale earlier values, not only probe placeholders.
     - §11.4 9314–9319: the shim is compiled per call shape, not per attach.
     - §11.4 9479 (the worked example's CAS).
     - §11.7 10287–10290 (`pending` as one acquire load that never takes; it now waits and takes the word).
     - §11.8 10376–10378 (the harness staging cell "exactly as" its CAS-appended diagnostic cell).
     - §11.10 10839.
     - Glossary 18512 (coalescing as a CAS merge) and 18546–18547 (the drain by `atomicswap`).
   - New behavior with no spec home yet: a frame top that meets a `pending` read skips that writer.

7. **Inspector.** RedstoneInspector's `src` and `test` name none of `DeviceHandle`'s parameters, `pending`, `stage!` or `StagingCell`. No pin bump is owed.

## 5. What the tests pin, each with the mutant that turns it red

All mutants run through `probes/mutants.py`; results are in `mutants.out`, `mutants2.out` and `mutants3.out`.

- **Budget testset** (four assertions):
  - four mixed-type pairs into an empty cell: `vararg`, `closure_offsets`.
  - a merge into a pending batch with a Symbol key: `merge_alloc`, `closure_offsets`.
  - one face of a 300-face writer: `wide_alloc`, `closure_offsets`.
  - `map_input` end to end: `map_input_alloc`, `closure_offsets`.
- **Concurrency** (4 stagers × 16 faces through one handle, 2000 drained frames; no torn batch, no lower level after a higher one drained, the last level stands): `stager_no_take` and `drain_ignores_busy`. `stager_no_take` went red on one run, so this pin is probabilistic.
- **A stage into a drained cell starts a fresh batch:** `no_mask_clear`.
- **A frame top that meets a stage in flight leaves the whole pending set to the next top:** `drain_ignores_busy`.
- **A door waits out a stage in flight and leaves every cell empty:** `door_tries`.
- **A replaying frame top skips a stage in flight, and the next top discards it under frame 3:** `replay_ignores_busy`.

## 6. Ready for phase B

- `probes/harness/`: `rt2.jl` (a copy of the lateness harness with `device=hot` and `count=on`), `rt2.sh`, `summ.py`, `gcstamp.c`, `libgcstamp.dylib`, and `phase_b.sh`.
- `phase_b.sh` runs three rows, three repeats each, at 80% load for 60 s:
  - `hil` on the ruled cell.
  - `hot` on the ruled cell, with skipped drains and late frames counted.
  - `hot` on the baseline.
- Run: `cd probes/harness; pmset displaysleepnow; caffeinate -i sh phase_b.sh ../phase_b.out 3; caffeinate -u -t 2`.
- The baseline is `probes/wt_baseline`, built from `probes/baseline.patch` (34 lines). In it the drain spins on busy with no safepoint, as Julia's lock on an `@atomic` field wider than a word spins.
  - A genuine `@atomic batch::B` field is not a small patch: to stay allocation-free its stager needs the shim typed on the writer, which is reading 2's handle parameter.
  - The baseline cannot count skips, because it never skips. It reports late frames and collections only.

## 7. Handed on, not done

- The gate on the final tree.
- The 4-face compile figures (fix the probe's assertion, rerun six lines).
- Phase B.
- The spec passages and the log entry, which are yours to write.

## 8. Found beside the increment

- `_replay_drain!` calls `_discard_staged!` dynamically with `frame` boxed past 511. That is 16 B per writer per replayed frame, as before this change.
- A 300-pair call is quadratic in its face lookups (54 µs). A `Dict` index would fix it, but it would be a second home for the schema.
- `_replay_writer` builds a `Writer` whose staging cell is never used.
- `step!(sim)` itself allocates 336 B per call through its keyword path.
