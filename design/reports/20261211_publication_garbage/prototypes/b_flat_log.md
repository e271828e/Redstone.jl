# Prototype B: a log the collector does not trace

## 1. Verdict

It works: the log copies each retained boundary into bits-type rows reserved at the door and never holds a published snapshot. In 12 harness runs at 10240 cells with the whole table logged (`log=on` and `log=small`, `log_max=4096`, at 1000 and 250 Hz), the prototype ran **no full collection** (baseline: 2 to 4 per run) and its worst pause was ≤ 1.1 ms (baseline: 10.7–12.8 ms); a selected log (`log = reads(...)`) behaves like `log=false`. The cost: about +5 µs per publication for the whole-table copy at 10240 cells (≈0 for a selection), `logged(sim)` building snapshots on call (70 ms and 1.9 GB for 20 001 rows, against 0.65 ms today), and a door-time reservation of `log_max + 2` rows (5.4 GB virtual at the default) that Julia counts as live heap.

Verified by running: everything in sections 4 and 5. Reasoned only: spec wording in section 6 and the hazards marked as such in section 7. Lateness figures in this session are noise: the machine was loaded (the prototype's own `log=off` row had 116 frames over tolerance).

## 2. What I built, per file

Patch: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/patches/b_flat_log.patch` (7 files, +661 −128). Probes: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/probes_b/` (`alloc_probe.jl` reservation and first-touch cost; `costs.jl` publish!/series/logged cost on either tree; `matrix_b.sh` harness rows into `results_b.txt`; `smoke.jl`).

- `src/dataplane.jl`: the old log section (`SnapshotLog`, `log!`, `_retain!`) replaced.
  - Row types: `LogStamp(t, frame, boundary)`; `StatusRow(roster, pacer)`; `WriterRow(totals, heartbeat, task_state)` with heartbeat `NaN` for none and task_state a `UInt8` index into `TASK_STATES`.
  - `TableRows{S}`: `pages::Vector{S}` (each page a store bundle of the run's own type, each eltype buffer holding `rows_per_page` rows end to end), `status` and `writers::Vector{Matrix{WriterRow}}` (writers × rows) per page, `rosters::Vector{Vector{String}}` interned, `noisy::Dict{Int,…}` holding `(recent, suppressed)` per writer by slot for rows whose drain took a diagnostic.
  - `SelectedRows{R,C}`: the compiled `Reader` and per page one `Vector{V}` per labeled entry.
  - `SnapshotLog{R}` with `R ∈ {Nothing, TableRows, SelectedRows}`: stamps pages, `n_slots`, `free` stack, `first`/`last` slots, `last_alone`, `order`, `next`, `live`, `cursor`, `stride`, `rows_per_page`.
  - Functions: `log!` (dispatched on the log's type, so the boxed snapshot passes with no allocation), `_claim_slot!`, `_make_room!`, `_place!`, `_retained_slots`, `_retained_count`, `_write_row!`/`_copy_row!` (generated unrolled `copyto!` per eltype), `_write_status!`, `_roster_index!`, `_widen_writers!`, `_store_values!`; readback `_rebuild_snapshot`, `_row_stores`, `_rebuild_status`, `_row_addr` (moves a `CellAddr`'s offsets to row r of a page so `gather_cell` reads in place). `LOG_PAGE_BYTES = 64 MiB`.
- `src/sim.jl`:
  - `_check_recording(call, build, …)` accepts `log::Reads`, resolves it for a table source, collects its `ReadResolution`s into the same throw, and returns the compiled log (`true`, `false` or a `Reader`); the 5 door sites rebind `log` to it.
  - `_open_run!` and `_enter_checkpoint!` take `log_selection` and the roster width.
  - `publish!` calls `log!(sim.run.log, reloaded latest)`.
  - `logged` goes through `_logged` per log type; `series` uses `_retained_slots`, stamps, `_column` per log type and `_assert_logged` for a selection.
- `src/show.jl`: `_log_line` per log type: `log: off`, `log: N snapshots`, `log: N rows of k reads`.
- `src/diagnostics.jl`: messages for `ReadResolution(:not_logged)` and `ArgumentInvalid(call = :logged, reason = :selected_log)`.
- Tests: `test/test_log.jl`, `test/test_lifecycle.jl`, `test/test_trace.jl` (section 5).
- Docstrings left stale: the `log` keyword on `init!`, `overlay!`, `restore!` and `replay!` (still described as a Bool), `Snapshot`, `logged`, `Series`, and comments citing §9.8 "by reference".

## 3. What changes for a user

- `log = true` logs the whole table, `log = false` nothing, and `log = reads(...)` only those entries. The read set resolves at the door, and its refusals are thrown together with the other keywords' refusals, before any write.
- `logged(sim)` builds its snapshots on call. Their values equal the published ones: table, t, frame, boundary, build, and status down to `recent`, `suppressed`, `totals`, `heartbeat`, `task_state` and `pacer`. Identity is gone: `logged(sim)[end] === latest(sim)` and `logged(a) == logged(b)` are now false. Under a selection, `logged` is refused as `ArgumentInvalid(:logged, :selected_log)`.
- `series` keeps its result and signature. On a selection it answers an entry whose resolved cell is one the selection logged, under any label; anything else is refused as `ReadResolution(:not_logged)`, every miss collected, with the logged labels as candidates. A leaf of a logged port (`q[1]` when `q` was logged) is a different cell and is refused too.
- Publication itself is unchanged: one snapshot per boundary, dying young; the log never holds it.
- Memory: a finite `log_max` reserves `log_max + 2` rows at the door. The OS commits pages as rows first touch them; Julia counts the whole reservation as live heap.

## 4. Measurements

Harness rows: 20 s, 10240 cells, `device=gui`. `base` is the untouched tree, `flat` this worktree, `flat_sel` this worktree with `"init:log=reads(q = get_output(\"stamp\", :q))"`. Command per row: `PG/harness/rt.sh <tree> cells=10240 hz=<hz> seconds=20 device=gui log=<log> label=<label> [init:log=…]`, run serially by `probes_b/matrix_b.sh`. The two sibling agents shared the machine throughout: lateness is not interpretable; `gcs`, `full`, pauses and `B_per_frame` are.

| label | hz | log | B_per_frame | gcs | full | heap_mb | maxrss_mb | late_p999_us | late_max_us | late_over_tol | overruns | reanchors | pause_p50_ms | pause_max_ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| base | 1000 | on | 100079 | 10 | 3 | 1946 | 2406 | 2407.7 | 12408.4 | 170 | 63 | 3 | 2.420 | 12.780 |
| flat | 1000 | on | 100082 | 2 | 0 | 5785 | 2892 | 1828.9 | 6680.0 | 123 | 45 | 2 | 1.090 | 1.090 |
| flat_sel | 1000 | on | 100080 | 305 | 0 | 32 | 587 | 1762.0 | 5710.0 | 77 | 35 | 1 | 0.180 | 0.420 |
| base | 1000 | small | 100096 | 53 | 4 | 520 | 1075 | 2208.6 | 11967.5 | 144 | 59 | 4 | 0.340 | 12.430 |
| flat | 1000 | small | 100078 | 69 | 0 | 440 | 1009 | 1912.4 | 7459.6 | 363 | 45 | 2 | 0.260 | 0.470 |
| flat_sel | 1000 | small | 100081 | 319 | 0 | 39 | 582 | 2151.5 | 4621.6 | 83 | 30 | 0 | 0.170 | 0.400 |
| base | 250 | on | 101688 | 7 | 2 | 509 | 987 | 4574.6 | 8809.2 | 76 | 9 | 0 | 2.270 | 10.700 |
| flat | 250 | on | 101750 | 0 | 0 | 5705 | 1474 | 584.0 | 2300.7 | 134 | 4 | 0 | - | - |
| flat_sel | 250 | on | 101606 | 74 | 0 | 28 | 577 | 355.0 | 3427.7 | 67 | 1 | 0 | 0.240 | 0.420 |
| base | 250 | small | 101686 | 7 | 2 | 437 | 971 | 4792.8 | 9792.5 | 73 | 7 | 0 | 2.200 | 11.550 |
| flat | 250 | small | 101655 | 12 | 0 | 420 | 954 | 504.0 | 4293.0 | 119 | 5 | 0 | 0.320 | 0.410 |
| flat_sel | 250 | small | 101607 | 75 | 0 | 25 | 584 | 359.2 | 3306.2 | 65 | 2 | 0 | 0.230 | 0.420 |
| flat | 1000 | off | 100073 | 321 | 0 | 35 | 587 | 2123.0 | 4810.2 | 116 | 50 | 0 | 0.150 | 0.540 |

Readings:
- `full = 0` and `pause_max` ≤ 1.1 ms in every flat row; `B_per_frame` unchanged, so the log adds no allocation in the loop.
- flat `log=on` ran 2 collections at 1000 Hz and 0 at 250 Hz: the 5.4 GB reservation counts as live heap, so Julia stretches the young interval. The single 1.09 ms pause probably sweeps about 1 GB of dead snapshot buffers (inferred, not profiled).
- The selection rows match `log=off`: about 300 young collections of about 0.17 ms.
- The flat rows predate the last source change, which sizes the writers' matrices to the roster at the door. It cannot affect them: the harness attaches before `init!` with 3 writers, the old default width.
- The many multi-ms LATE stalls appear in every configuration, `flat log=off` and the selections included: machine noise. Rerun on a quiet machine before reading lateness.

**Publication cost per boundary.** `probes_b/costs.jl` times `Redstone.publish!(sim, roster, nothing)` call by call on a stopped sim: 5000 fresh boundaries, then 5000 steady. Command: `julia -t auto --startup-file=no --project=<tree>/test probes_b/costs.jl <tree>`.
- Timings are bimodal: the same path reads 1.3 µs or 5 µs from pass to pass, likely core-type migration. I quote the second pass, p50 in µs.
- Prototype: off 1.33, on 6.6 (rows still fresh), small (`log_max=64`, rows reused) 3.7, selection 1.33.
- Baseline: off 1.33, on 1.33, small 1.33.
- So the whole-table copy costs about 2.4 µs on rows in cache and about 5 µs on fresh rows; the selection costs nothing measurable.
- Baseline `on` showed fresh_max 8.5 ms and steady_max 1.5 ms. The prototype's worst cases were 0.9 ms once in the first pass, otherwise ≤ 0.3 ms.
- First touch (`alloc_probe.jl`): reserving 5.4 GB takes 5.4 ms with no RSS growth. Copying a fresh 80 KB row: p50 4.2 µs, p99 13 µs, one 6.2 ms outlier in 2000 rows. An already-touched row: 2.5 µs.

**Reads after a 20 001-row unpaced run** (same probe, `series(sim, reads(q = get_output("stamp", :q)))`):

| | prototype | baseline |
|---|---|---|
| `log=on` series | 0.96 ms, 1.56 MB | 1.07 ms, 10.7 MB |
| `log=on` logged | 70 ms, 1898 MB | 0.65 ms, 10 MB |
| selection series | 0.64 ms, 1.56 MB | n/a |
| `log_max=64` (66 rows) series / logged | 0.07 ms / 0.17 ms, 6.3 MB | 0.09 ms / 0.0 ms |

## 5. Tests

Gate flags throughout: `JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl <files>`.

- Final source: `dataplane roster bindings devices trace lifecycle show diagnostics readers adaptive failures discrete localization stepper lattices precompile log store`: 5095 assertions, all passed.
- `julia --project=examples -e 'using Pkg; Pkg.test()'`: 344 passed.
- Not run: the full gate (`sim.jl` and `dataplane.jl` route to "all of it"). The unrun files (`build`, `executor`, `trim`, `linearize`, `test_library_*`, `conditions`, …) do not call `logged`, `series` or `sim.run.log`.

Tests changed because the new contract makes the old form wrong:
- `test_log.jl`: "the log is the publications themselves" now asserts a copy equal to `latest`, not the same object (renamed); the re-decimation test reads `.order`'s stamps instead of `.snaps`; the retention-keyword test checks the reserved pages instead of `snaps`' sizehint.
- `test_lifecycle.jl:564` (`=== latest`) and `test_trace.jl:1794` (`logged(outside) == old_log`) now compare boundary and table by value.

New tests in `test_log.jl`:
- Thinning against an independent oracle of §11.2's amortized sketch (ordinals only), checked after every frame for 100 frames at `log_every ∈ {1,3}` × `log_max ∈ {1,2,3,5,7,8}`, together with `series` boundaries, `live ≤ log_max` and `n_slots ≤ log_max + 2`.
- Status round trip: totals monotone, exactly one noisy row carrying the `UnboundedRun` advisory, the terminal row's writers and pacer equal to `latest`'s.
- A device attached between `step!`s widens the writers' matrices, and each row keeps its own roster.
- Field handles (`handle_model()`) logged by reference.
- Selection: equal to the full log's `series` with thinning, `:not_logged` misses collected, `logged` refused, door refusals collected beside a bad `log_every`, the show line.
- `allocated_bytes(run!)` equal across `log=false`, the whole table and a selection, over 1000 frames at `log_max = 64` (several thinning generations).

## 6. Report in particular

**Storage layout as built.**
- Slot s is column `(s-1) % rows_per_page + 1` of page `(s-1) ÷ rows_per_page + 1`.
- Whole table: a store bundle per page, of the run's own type, so `gather_cell` reads a row in place through `_row_addr`; beside it a `StatusRow` vector and a `WriterRow` matrix per page.
- Selection: a typed vector per entry per page, filled by the compiled `Reader` (`_read_entries` over the published store). Stamps sit in their own pages.
- `rows_per_page = clamp(64 MiB ÷ row_bytes, 1, log_max + 2)`: about 809 rows per page at 10240 cells, one page for a small selection.
- Commit: a finite bound allocates all its pages at the door; an unbounded log adds pages as it fills, the only in-loop allocation the log makes. A row's first touch pays page faults inside the frame (measured above).
- Every boundary is copied once, into `last`'s slot. A retained boundary keeps that slot, so retention never copies twice.

**The thinning's invariant.** I deviated from the brief's "moves rows in place": thinning moves slot numbers, never rows. A whole-table row move costs an 80 KB copy; a slot move costs 16 bytes.
- At each generation's start `order[i]` holds the slot of ordinal `stride·i` past first, for i in 1..log_max (today's invariant).
- While thinning, the k-th retained append does constant work: it pushes slot `order[2k-1]` onto `free`, copies `order[2k]` into `next[k]`, claims the freed slot for the new boundary and places it at `next[log_max÷2 + k]`.
- When the cursor passes `log_max`, `order` and `next` swap. The once-per-generation `filter!` is gone.
- The logical middle is always `next[1:k] ++ order[2k+1:end] ++ next[half+1:half+k]`.
- The three guarantees hold: `live ≤ log_max` at every boundary; coverage global at `log_every·2^k`, identical to the sketch (tested); endpoints outside the bound, with at most `log_max + 2` slots in use.

**Choices under a selection.** `logged` is refused: no whole table exists to rebuild. `series` answers exact-cell matches under any label and refuses the rest. A selected log keeps only stamps, no status; the terminal counters stay readable through `latest(sim).status`. Not built: storing the selection as a compressed sub-table so that leaves of logged ports also derive.

**The status, whole table.**
- No heap object per boundary: totals, heartbeat, task_state and pacer go into bits rows, and the writer names are interned once per roster.
- A rebuilt snapshot's `recent` and `suppressed` are those of its own boundary, kept by reference in `noisy` only for rows whose drain took something; on a quiet row they are `EMPTY_RECENT` and `KindCounts()`, as published.
- So `totals` stays monotone, the terminal row carries the final counters, and a noisy boundary keeps its ring until thinning drops the row.

**D-023 and the spec (reasoned).**
- D-023's "log = retained snapshot references, zero copies, preallocated buffers rejected" becomes: the log copies each retained boundary's table and status into bits-type rows reserved up to the bound at the door, and never holds a published snapshot. D-023's rejection of preallocation is reversed for the log only; publication keeps its GC-over-reuse trade.
- §11.2 would say: "The log is a set of copied rows; `logged` builds snapshots on call; `log` also takes a read set, whose log answers `series` for its own cells only. The bound is a count of rows, and `log_max + 2` rows are reserved when the run opens." The mechanism sketch would move slots, and the "physical compaction once per generation" sentence would go.
- §9.8's logging budget would say: "One row copy per boundary into storage reserved at the door, which the collector neither traces nor frees during a run; under a finite bound the loop allocates nothing for the log." Its field-handle paragraph would say that reference cells are copied as references into pointer rows that a full collection marks.
- §11.8's "Composition with the log" holds unchanged.

## 7. Hazards and what I did not check

- The reservation counts as live heap: 5.4 GB per door at 10240 cells and the default `log_max`. It lengthens the young interval, so the remaining young pauses may grow (one of 1.09 ms here). A model ten times wider, or a huge finite `log_max`, could cross Julia's memory limit or Linux overcommit; neither was checked. An anonymous `Mmap` reservation outside Julia's accounting would avoid this, at the cost of adding the Mmap stdlib as a dependency. Each door reserves afresh, and the previous reservation is freed only by the next collection.
- `logged` on a full whole-table log allocates the table again: 5.4 GB at 65536 rows. A lazy view would need a ruling, because a row is rewritten once the run continues.
- Reference-typed cells are copied as pointers into pages that full collections mark. Pointer pages are zero-filled at allocation, so they commit up front (small in practice).
- Widening the writers' matrices happens in the loop when a device attached after the door makes the roster outgrow the width: one copy of every page's writer matrix per growth.
- An unbounded log allocates a 64 MiB page in the loop every page-full of rows. Not measured.
- Lateness is unread throughout; no CPU pinning, no other `-t` layouts, no Linux run. The full gate was not run.

## 8. What landing it would take

- Files: `src/dataplane.jl` (about +390 net), `src/sim.jl` (about +60), `src/show.jl`, `src/diagnostics.jl`, `test/test_log.jl`, and two one-line test edits.
- Also: docstrings for the `log` keyword on the 4 doors and for `logged`, `Snapshot`, `Series` and `SnapshotLog`; a `pending.md` deviation entry until the spec moves; the full gate.
- Rulings the user would make:
  1. D-023 and D-137 revised as in section 6: the log copies, and the reservation is made at the door.
  2. `log` accepting a read set: its semantics, `logged` refused under it, exact-cell matching in `series`, and whether leaves of logged ports should derive.
  3. The diagnostic surface: a `ReadResolution` reason `:not_logged` and `ArgumentInvalid(:logged, :selected_log)`, or a new kind.
  4. The memory policy: reserve at the door counted by the GC (as built), reserve outside it with `Mmap`, or commit in pieces.
  5. Whether `logged` may cost a full copy, or should become lazy or windowed.
  6. Whether a selected log keeps any status.
- No inspector impact: the descriptor's format and the names the inspector calls are unchanged.