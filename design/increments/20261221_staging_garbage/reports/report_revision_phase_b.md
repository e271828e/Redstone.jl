## 1. Worktree state and verdicts

All five rulings are built. The gate, the examples and every mutant pass on the revised tree, and phase B has run. One thing is open: in two of three runs the hot stager's row holds one stall of about 950 µs with 9 and 11 late frames. The baseline has none, and the stall is not attributed (section 7).

- **Worktree:** `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/wt`, detached at `6169982b`. Nothing is committed and the worktree was not moved.
- **Diff:** 11 files, +501 −85: `src/dataplane.jl`, `src/devices.jl`, `src/precompile.jl`, `src/sim.jl`, `test/test_dataplane.jl`, `test/test_devices.jl`, `test/test_diagnostics.jl`, `test/test_lifecycle.jl`, `test/test_roster.jl`, `test/test_trace.jl`, `test/utils.jl`.
- **Gate:** 13803/13803 assertions in 37 files (`probes/gate_rev.out`).
- **Examples:** Longitudinal 344/344 (`probes/examples_rev.out`).
- **Routed row** (`dataplane roster bindings devices trace lifecycle log`, plus `precompile` since that file changed): 2025/2025 in 8 files.
- Every path below is under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/staging_garbage/`. Milestones are appended to `notes_prototype.md`.

## 2. The revision, per ruling

**Ruling 1, the late discard as `_discard_late_batch!`:** kept as built. No hunk.

**Ruling 2, no mask on a busy span:**
- `_merge_cell!` (`src/dataplane.jl`) loses `Base.sigatomic_begin()`/`sigatomic_end()`. Its citation tag drops §12.4 and D-268, and its comment drops the mask sentence. It now reads "Every offset is read before the take, and an empty cell's stale mask of bytes is cleared first."
- `_pending_slot` (`src/devices.jl`) loses its mask; its tag drops §12.4 and D-268.
- The trap above `_try_pending!`, where the helpers are defined, now states the guard once, with the accepted hazard (ruling 3):

      # Only the loop inside a frame tries; every other taker waits, yielding as it spins.
      # A busy span holds no call, allocation, yield or safepoint, so an ordinary interrupt
      # cannot land in it. A forced one can, and leaves the word busy for good.

- No mask and no comment about one remains in the cell code. The masks held by `run!`'s and `step!`'s tails are untouched.
- IR check on the revised tree (`probes/busy_ir3.jl`, `ir_copy_slot.ll`, `ir_merge_cell2.ll`): between the `cmpxchg` and the release store there are only loads, stores and `memmove` or `memset`. Each `yield` sits on the retry path.

**Ruling 3, the forced interrupt:** nothing is built against it. The one sentence beside the helpers is the last line above.

**Ruling 4, `pending` at zero with nothing pending:**
- `_pending_slot` throws on a bad slot (`writer.types[slot]`), then reads the layout and offsets.
- A first take, `_copy_slot!(cell, bit_at, value_at, Ptr{UInt8}(C_NULL), value_size)`, reads only the slot's mask byte and returns `nothing` before any allocation. That covers an empty cell and a clear bit.
- A set bit allocates the buffer and takes again with its pointer to copy the bytes, then rebuilds the value through `_loaded`. If a drain emptied the cell between the two takes, the read returns `nothing`.
- The new helper `_copy_slot!(cell, bit_at, value_at, destination, value_size)` does wait, read the bit, copy unless the destination is null, and leave pending, with no call or allocation in its span.
- Pins: a new testset in `test/test_dataplane.jl`, "a `pending` read that finds no value allocates nothing: an empty cell, a batch without the face (§9.8, §11.7)". It reads 0 B through `allocated_bytes` at four sites:
  - :569, a `Float64` face, the cell empty;
  - :570, an `SVector{3,Float64}` face, the cell empty;
  - :572 and :573, the same two faces, a batch pending with only `k` staged;
  - :574 checks the values.

**Ruling 5, a `stage!` in the precompile workload:** kept. `src/precompile.jl` gains two hunks:
- In `workload()`, between `init!(sim, …)` and `step!(sim)`: `stage!(sim, "disturbance" => 0.1)`.
- After `precompile(_keep_logs_mapped, ())`:

      # A device's one-pair `stage!` of a `Float64`, whatever its writer: the shim
      # `workload`'s harness stage compiles, on the device route.
      precompile(stage_writes!, (Writer, Tuple{Pair{String,Float64}}, ClaimIndex, DiagCell, String, Nothing))

- `test_precompile`, which traces a fresh process running `workload()`, still compiles no Redstone method.

## 3. Reading 5: `stage!` in the precompile workload

- **Seam:** the shim's one-time compile, which no longer depends on the writer, against the package's build.
- **Taken:** the two lines above. They cover the call shape `Tuple{Pair{String,Float64}}` on both routes:
  - the harness route (`device::Nothing`, a `Layout`) through `workload()`'s `stage!(sim, …)`;
  - the device route (`device::String`, `layout::Nothing`) through the `precompile` statement, since the file has no device of its own.
  - `_stage_findings!`, taken unspecialized and compiled once with the shim, is kept in the cache too.
- **What still compiles at a first call:**
  - each user handle's own thin `stage!(handle::DeviceHandle{B,G}, …)`, the 3.8–5.4 ms left;
  - every other call shape, since the shim specializes on the pairs' tuple type: a first four-pair call 27–36 ms, a first `Int` to a `Float64` face 23–29 ms, unchanged by the lines.
- **Rejected:** the file as it was.
- **Probe:** `probes/precompile_probe.sh` and `.out`. Two cycles, alternating without and with. Fresh processes, `--startup-file=no`, default flags, a quiet machine (load about 2). Figures in ms:

| first one-pair `stage!` | without | with |
|---|---|---|
| 4 faces, harness | 105.5, 109.5 | 4.9, 4.9 |
| 4 faces, device | 101.3, 95.5 | 3.8, 3.8 |
| 300 faces, harness | 105.6, 110.8 | 5.4, 4.9 |
| 300 faces, device | 93.1, 103.7 | 3.8, 3.8 |

- The package's precompile and load reads 15.3 and 15.6 s without, and 15.6 and 15.6 s with. Its load alone is 0.24 s both ways. The cost to the build is within the noise.
- **Hunks under the alternative:** none. `src/precompile.jl` would stay as master has it.

## 4. `pending`'s figures

Same probe as before (`probes/pending_alloc.jl`); master is `probes/wt_master`, a `git archive` of `6169982b`.

| face | master | revised tree |
|---|---|---|
| Float64, not pending | 0 B, 0 objects | 0 B, 0 objects |
| SVector{3,Float64}, not pending | 0 B, 0 objects | 0 B, 0 objects |
| Float64, pending | 192 B, 6 objects | 80 B, 4 objects |
| SVector{3,Float64}, pending | 224 B, 6 objects | 128 B, 4 objects |

## 5. Pins touched or added, with their mutants

Revised tree, every mutant in `probes/mutants.py`, all red (`probes/mutants_rev.out`). Lines are in `test_dataplane.jl` unless marked as `test_trace.jl`.

- New: `pending` with no value allocates nothing:
  - `pending_alloc_first` (the buffer made before the first take) :569 :570 :572 :573;
  - `pending_bit_ignored` (every bit read as set) :572 :573 :574.
- Budget: `vararg` :538; `closure_offsets` :538 :540 :548 :559; `merge_alloc` :540; `wide_alloc` :548; `map_input_alloc` :559.
- Concurrency: `drain_ignores_busy` :598, `stager_no_take` :598.
- Fresh batch: `no_mask_clear` :609 :611.
- Frame top skips a stage in flight: `drain_ignores_busy` :624 :625 :629.
- A stager waits out a stage in flight: `stager_no_take` :643.
- A door waits: `door_tries` :660 :664.
- A replaying top skips a stage in flight: `replay_ignores_busy` `test_trace.jl:1306`, also red at :1330.
- A replaying advance's tail waits: `late_tries` `test_trace.jl:1326`.

## 6. The patch against master's tip

- `probes/prototype_final.patch`: 905 lines, 11 files.
- Master's tip as `git rev-parse master` gave it: `85825db3c4d51c44bc49d1d618f864e38fb9d6e2`.
- In a throwaway export (`probes/tip_export`, `git archive` of that tip), `git apply --check` exits 0: it applies cleanly.
- `probes/wt_baseline` is rebuilt from the revised tree plus `probes/baseline.patch` (18 lines of difference in `src/dataplane.jl`).

## 7. Phase B

**The run:**
- Before starting, `ps` showed no `julia` process at all.
- Run by the protocol: in the background, display asleep, under `caffeinate -i`, the last command waking the display, no tool call until the notice.
- 15 result lines, no failure (`probes/phase_b.out`). Load average 2.4–3.0 throughout.
- Rows: cells=10240, hz=1000, busy=0.8, 60 s, log off.

**Tables.** Each cell is min/median/max of three repeats. No row had a collection, so total pause and longest pause read 0 and none throughout.

| row | B a frame | collections | worst lateness, µs | frames > 200 µs late | overruns | peak debt, µs | p99.9, µs |
|---|---|---|---|---|---|---|---|
| hil_ruled | 0/0/0 | 0/0/0 | 63.5/64.6/78.6 | 0/0/0 | 0/0/2 | 0/0/18.5 | 19.7/24.1/28.2 |
| hot_ruled | 0/0/0 | 0/0/0 | 65.5/946.5/979.7 | 0/9/11 | 0/3/3 | 0/912.5/949.8 | 33.2/33.3/35.8 |
| hot_baseline | 0/0/0 | 0/0/0 | 49.0/52.4/60.3 | 0/0/0 | 0/0/0 | 0/0/0 | 30.7/31.5/32.2 |
| late_ruled | 125/125/125 | 0/0/0 | 70.9/71.3/76.4 | 0/0/0 | 0/0/0 | 0/0/0 | 21.0/21.2/30.3 |
| late_ruled_pre | 15/15/15 | 0/0/0 | 64.8/66.1/72.8 | 0/0/0 | 0/0/0 | 0/0/0 | 18.3/20.7/29.8 |

- **Hot rows:**
  - `hot_ruled` tried 120000/120000/120000 drains, and skipped 3790/3945/4124: 6.3–6.9% of the hot writer's 60000 frame tops. The tried count includes the harness writer's tops, which never skip.
  - `hot_baseline` counts 0 tried and 0 skipped by construction: the counter is off on that row, and its drain spins instead of skipping.
  - Stages per run: 391–393 M on both.
- **Late rows:** `first_stage_ms` is 36.2/36.4/37.2 without the probe's `precompile` and 9.6/9.8/10.1 with it. That figure runs from the dispatch to the device's first four-pair stage.
  - The package workload's one-pair line is in the tree for both rows. The 36 ms is the four-pair shape's compile plus the body's.
  - Neither row disturbed the loop: no late frame, no debt.
  - The B a frame (125 against 15) is the compile's own garbage, spread over 60000 frames.
- **`hil_ruled` beside the records:**
  - Step 4's record (trace on): 4/5/5 collections, 2.38/2.41/2.81 ms of pause, 8/17/19 late frames, worst 1061/1246/1429 µs. This row reads 0 collections, 0 ms, 0 late frames, worst 63.5/64.6/78.6 µs.
  - The lateness report's quiet rows (devices none or the GUI stand-in): no frame later than 63 µs, p99.9 16–25 µs, no collection, no overrun. This row matches them within a few µs: worst 78.6 µs in one repeat, p99.9 up to 28.2 µs, and 2 overruns with 18.5 µs of peak debt in one repeat.

**Disturbed:** `hot_ruled` repeats 1 and 3 each hold one stall.
- One late frame with no counted cause, then a chain of 8 and 10 late frames as the debt drains.
- 3 overruns, and one frame computing about 640 µs against a median of 445 µs.
- `hot_baseline` holds none.
- The two rows differ by more than the cell: only `hot_ruled` runs the counting `_drain!` that `count=on` installs.
- I cannot tell the machine, the counter and the ruled cell apart without reruns, so I did not rerun.

**Accepting figures of the rulings file:**
1. The gate and the examples pass: **met**, 13803/13803 and 344/344.
2. `allocated_bytes` reads zero on a clean `stage!` through a handle (four mixed types, one face of 300, a merge, `map_input`), and every drain that read zero still does: **met**, pinned, each with a red mutant; the gate is green.
3. The staging device of `rt2.jl` at 80% load for 60 s has no collection, and its lateness reads as the quiet rows: **met**. 0 collections and 0 B a frame in all three repeats; lateness within a few µs of the quiet rows.
4. The count of drains that skip, on the ruled cell and on the baseline: **met as a figure**.
   - 3790–4124 skips a minute on the ruled cell; the baseline never skips, since it spins.
   - Beside it: the unexplained stall above on two of the three ruled runs, and none on the baseline.

## 8. Handed on

- The `hot_ruled` stall: whether to rerun it, and with what. One option is `hot_ruled` with `count=off` beside `hot_baseline`, which separates the counter from the cell. It needs your leave.
- The spec passages, `design/pending.md` and the log entry, which are yours. The facts they need:
  - The busy span's guard (no call, allocation, yield or safepoint), and the forced interrupt accepted.
  - `pending` takes the word twice when it finds a value.
  - The workload's one-pair `stage!` covers `Pair{String,Float64}` on both routes.
  - The late discard compiles once per writer type at the first replaying advance's tail: 4.4–5.2 ms, outside any frame.
- The door test's kill of `door_tries` still depends on a 0.2 s window.

## 9. Found beside

- `probes/harness/rt2.jl`'s `count=on` had never taken effect, through world age. It now installs at top level; the probe alone is affected.
- `map_input`'s generator (`src/bindings.jl:104`) closes over `K`, the field names. It compiles once per field count, not per type.
- Master moved past `6169982b` only in `src/build.jl`, `test/fixtures.jl`, `test/test_build.jl` and `design/`, none of them in my diff. The patch applies to the tip as it stands.
