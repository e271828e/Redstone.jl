# Prototype C: leased publication (`wt_leased`)

## 1. Verdict

It works. A paced deviceless run at 10 240 cells and 1 kHz now allocates 0 B per frame and runs no collection in 10 s, against 99 184 B and 156 collections at baseline. With devices, what remains is the devices' own garbage. `publish!` goes from 1.29/5.08/131 µs (p50/p99/max) to 1.21/1.33/10.3 µs. The cost is a changed reader contract. A snapshot a device takes is lent until that handle's next take, and `latest(sim)` returns an owned copy. `Snapshot` becomes a mutable struct, and D-023's binding rule and its "preallocated rings rejected" line must be rewritten. The log keeps today's cost: one copy per retained boundary.

## 2. What I built, per file

- `src/dataplane.jl`
  - `Snapshot` is now a `mutable struct`. `t`, `frame`, `boundary` and `status` are mutable. `store` and `build` are `const`. Two new fields: `const pooled::Bool` and `copied::Union{Nothing,Snapshot{T,S}}`, the owned copy of a pooled record's current publication.
  - `Base.copy(::Snapshot)` makes an owned copy: fresh store buffers and a fresh writers vector, with the `WriterStatus` records shared.
  - New `HazardSlot` (`@atomic held`).
  - `hold_latest!(hazard, published)` is the take.
  - `free_snapshot!(pool, hazards, published, store, build)` is the loop's pick: the first pooled record that neither `latest` nor any slot names, else a new one pushed onto the pool. `_named` is the scan.
  - The log: `SnapshotLog.last` is removed. `log!` takes the concrete snapshot and runs before the store of `latest`. `first` and each retained middle entry are owned copies, via `_logged_copy!`, which also sets the record's `copied`.
- `src/store.jl`: `capture_stores!(captured, bundle)`, an unrolled `copyto!` per eltype store with no allocation.
- `src/roster.jl`: `DataPlane(layout, store)` gains these fields:
  - `pool::Vector{<:Snapshot}`, concretely typed at construction.
  - `hazards::Vector{HazardSlot}`: the inspection slot, then one slot per handle ever attached.
  - `inspected::HazardSlot`: the same object as `hazards[1]`, read through its own field because `attach!` grows the vector.
  - `inspection::ReentrantLock`.
- `src/devices.jl`:
  - `DeviceHandle` gains `const hazard::HazardSlot`.
  - `latest(handle)` is the take (`hold_latest!`), and `wait_next_snapshot` inherits it.
  - `_assert_lent(handle, snapshot)` refuses a pooled snapshot the handle's slot no longer names, as `DeviceContractMismatch(:released_snapshot)`. It is called in `gather(handle, snapshot)` and `peek`.
  - Docstrings of `latest(handle)` and `wait_next_snapshot` updated.
- `src/diagnostics.jl`: the reason `:released_snapshot` and its message.
- `src/sim.jl`:
  - The constructor passes the store to `DataPlane`.
  - `attach!` creates the handle's slot and pushes it onto `plane.hazards`. It is never removed.
  - `publish!`: picks a free record; writes `t`, `frame` and `boundary`; runs `capture_stores!`; builds the status in place; clears `copied`; runs `log!`; then does a sequentially consistent store of `latest`, then the counter as before.
  - `_status` becomes `_status!(writers, …)`, which `resize!`s and fills the record's own vector.
  - `latest(sim)`: takes the plane's slot under `inspection`, returns `copied` or makes the copy and stores it there, then releases the slot.
  - New `_published(sim)`: a raw load for the loop's own task. `_stop_hit`, `_record` and `_report_join_timeout!` use it.
  - `logged` appends `latest(sim)` as the terminal endpoint unless it is `===` the last retained entry.
- Tests: 4 test files changed, listed in section 6.
- Docstrings: those of `Snapshot`, `latest`, `publish!`, the log and the plane are updated. The ones on `signal(snapshot)`, `gather(snapshot)` and `logged` still say "nothing in a published snapshot is ever written again". They are stale, and true only of owned snapshots.

Patch: `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/patches/c_leased.patch` (10 files, +281 −115). Probes are in `/Users/miguel/.julia/dev/Redstone.jl-worktrees/publication_garbage/probes_c/`:
- `series.sh`: the four rows.
- `publish_cost.jl`
- `race.jl`
- the raw outputs: `baseline_10s.txt`, `leased_10s.txt`, `final_10s.txt`, `publish_cost.txt`, `race.txt`, `tests_run{1,2,3}.txt`.

## 3. Contract changes as a user meets them

- **Lent snapshots.** `latest(handle)` and `wait_next_snapshot(handle)` return a snapshot lent to that handle. It holds still until the same handle's next take, whichever task makes it. After that the loop may rewrite it in place. To keep one longer, call `copy(snapshot)`, which costs one table copy.
- **Lease check.** `gather(handle, s)` and `peek(view, handle, s)` refuse a lent snapshot past its lease as `DeviceContractMismatch(reason = :released_snapshot)`.
- **`latest(sim)` returns an owned copy.** Nothing writes it again, so it can be held across `step!` and compared with the next. Two calls with no publication between return the same object. Beside a running loop, each call that finds a new boundary copies the table: 84 kB at 10 240 cells. A high-rate poller should go through a handle instead.
- **The log.** `logged(sim)` returns owned snapshots, and `logged(sim)[end] === latest(sim)` still holds. `series` is unchanged.
- **`Snapshot` is mutable.** Code that stored snapshots in sets or dictionaries keyed by value now keys by identity. No such use exists in `src/`, `ext/` or `examples/`. The inspector repo does not call `latest`, `logged` or `wait_next_snapshot`; I grepped and found none.
- **Harness unchanged.** It reads `latest(sim).status.pacer` (now an owned copy after the run) and holds `latest(handle)` in the GUI stand-in only until its next take, so it runs as is.

## 4. Measurements

Command per row: `PG/harness/rt.sh <tree> cells=10240 hz=1000 seconds=10 log=<log> device=<device> label=<x>`, with `<tree>` absolute: `/Users/miguel/.julia/dev/Redstone.jl` for the baseline, `.../publication_garbage/wt_leased` for the prototype. `probes_c/series.sh <tree> <label>` runs the four log-off rows in order. B_per_frame and gcs are exact. Lateness is indicative only. Series A was taken right after the baseline on a fairly quiet machine. Series B ran on the final code while other agents loaded the machine: compute_p50 reads 372 µs in its tail row against 252 µs, so CPU time was being stolen, and none of its stalls is a collection (gcs = 0).

| row | tree | B_per_frame | gcs | full | pause_p50/max ms | late_p999_us | late_max_us | late_over_tol | overruns | reanchors | compute_max_us |
|---|---|---|---|---|---|---|---|---|---|---|---|
| none, log off | base | 99184 | 156 | 0 | 0.150/0.220 | 34.8 | 76.9 | 0 | 0 | 0 | 339.8 |
| none, log off | leased A | **0** | **0** | 0 | – | 107.0 | 138.1 | 0 | 0 | 0 | 455.2 |
| none, log off | leased B | 0 | 0 | 0 | – | 3480.6 | 8772.7 | 129 | 58 | 4 | 7230.2 |
| tail, log off | base | 99424 | 156 | 0 | 0.140/0.350 | 98.2 | 310.3 | 2 | 2 | 0 | 451.1 |
| tail, log off | leased A | **0** | **0** | 0 | – | 35.1 | 71.5 | 0 | 0 | 0 | 328.0 |
| tail, log off | leased B | 1 | 0 | 0 | – | 9552.0 | 17308.2 | 1987 | 697 | 45 | 5330.5 |
| gui, log off | base | 100062 | 158 | 0 | 0.160/0.310 | 33.8 | 95.7 | 0 | 0 | 0 | 339.4 |
| gui, log off | leased A | **638** | **0** | 0 | – | 43.0 | 74.8 | 0 | 0 | 0 | 336.7 |
| gui, log off | leased B | 643 | 0 | 0 | – | 2157.3 | 9775.9 | 37 | 17 | 4 | 517.8 |
| gui+churn, log off | base | 133196 | 201 | 0 | 0.170/0.530 | 112.5 | 945.5 | 8 | 4 | 0 | 459.8 |
| gui+churn, log off | leased A | **33500** | **45** | 0 | 0.230/0.310 | 35.9 | 103.5 | 0 | 0 | 0 | 408.3 |
| gui+churn, log off | leased B | 33024 | 45 | 0 | 0.260/1.310 | 8237.3 | 28887.5 | 147 | 68 | 16 | 658.4 |
| gui, log on | base | 100075 | 7 | 2 | 3.120/15.760 | 7114.3 | 15621.4 | 509 | 127 | 26 | 1330.5 |
| gui, log on | leased | 100080 | 7 | 2 | 3.460/16.380 | 4269.0 | 16200.3 | 263 | 53 | 7 | 1760.2 |

(The two log-on rows ran in series B's contended window.)

Readings:
- The devices alone cost: tail 0 B per frame; the GUI stand-in 638 B per frame (its JSON), against 878 B at baseline; gui+churn 33.5 kB per frame (the churn device's 20 MB/s plus the GUI), against 34.0 kB at baseline.
- The pacer's `sleep` evidently allocates nothing measurable, since the deviceless run reads 0 bytes.
- With the log on, the cost is unchanged, as the brief expected: one copy per boundary, the same full collections.

**`publish!` time per call**, 20 000 back-to-back calls on a stopped deviceless sim at 10 240 cells. Command: `julia -t auto --startup-file=no --project=<tree>/test probes_c/publish_cost.jl <tree> 10240 20000`.

| tree | p50 µs | p99 µs | max µs | mean µs | B/call | gcs (batch) |
|---|---|---|---|---|---|---|
| base | 1.29 | 5.08 | 131.1 | 1.99 | 82800 | 150 |
| leased | 1.21 | 1.33 | 10.3 | 1.21 | 0 | 0 |

The copy itself (82 kB of `copyto!`) costs the same either way. What disappears is the tail: the allocation, the page faults and the collections the allocation triggers.

**Protocol stress.** Command: `julia -t auto --startup-file=no --project=<tree>/test probes_c/race.jl <tree> 60 [mutant]`. The setup is an unpaced run of 60 000 frames at 2048 cells with:
- three checker devices, two on `wait_next_snapshot` and one on `latest`. Each checks every lent snapshot is whole (all cells equal and equal to `t`), then spins, then re-checks that `t`, `boundary` and the cells are unchanged;
- a task with no handle polling `latest(sim)` and re-checking the owned copy it held last;
- a negative-control device that reads its previous snapshot after the next take.

| mode | checker takes | torn | moved | inspector takes | bad | control changed after lease | pool |
|---|---|---|---|---|---|---|---|
| sound | 20568 / 154200 / 22975 | 0 | 0 | 280874 | 0 | 1035 | 7 |
| mutant (take stores no slot) | 18341 / 168531 / 18185 | 5 / 13 / 2 | 48 / 134 / 31 | 305817 | 4198 | 2348 | 2 |

So the checks have teeth: they catch rewrites at once when the slot is removed, and see none with it. The pool reached 7, exactly the bound of 5 slots plus 2.

## 5. Tests

All runs used the gate's flags (`JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl …`) with `REDSTONE_TEST_WORKERS` set.

- **Run 1**, 15 files (the routed row `dataplane roster bindings devices trace lifecycle log`, plus `diagnostics show linearize conditions readers failures events discrete`): 5216 assertions, 4 failed, all by design (section 6).
- **Run 2**, the same plus `stepper store continuous`, after the test changes: 5490 assertions, 2 failed, both in `test_stepper.jl` and by design.
- **Run 3**, `stepper diagnostics devices` after the stepper change: 1698 assertions, 1698 passed, 0 failed. This includes the new lease testset and the new message assertion.

Not run:
- The full gate. `sim.jl` and `store.jl` route to "all of it", but the brief forbids the gate.
- `build`, `precompile`, the library files, the examples.

The package precompiled with its workload without error.

## 6. Report in particular

**The protocol as built**
- Each device handle owns one `HazardSlot`, and the plane one more for `latest(sim)`. The plane keeps every slot ever registered, so a detached handle stays covered.
- **Reader** (`hold_latest!`): `s = load_acq(latest)`. Then loop: `store_sc(slot, s)`; `c = load_sc(latest)`; if `c === s` return `s`, else set `s = c` and repeat.
- **Loop** (`free_snapshot!`, `publish!`):
  1. `cur = latest`, read monotonic, since the loop is its only writer.
  2. Pick the first pooled record `r` with `r !== cur` and no `load_sc(slot) === r`. If none exists, allocate one.
  3. Rewrite `r`, run `log!` (which may set `r.copied`), then `store_sc(latest, r)`, then the counter under the lock (the §12.3 order is unchanged).
- **`latest(sim)`**: under `plane.inspection`, take into `inspected`. Return `r.copied`, or set it to `copy(r)` and return that. Release the slot with a release store.

**Invariant.** The loop writes a pooled record only while no slot names it and it is not `latest`. A record a reader has validated (its reload saw it in `latest` after its slot store) stays named by that slot until the reader's next slot store. So it is never written while the reader may read it.

**Argument**
- **The Dekker pair.** The reader's `store_sc(slot)` then `load_sc(latest)` face the loop's `store_sc(latest = newer)` at publication k, then its `load_sc(slots)` at publication k+1. Order these four in the single total order sequential consistency guarantees (SC):
  - If the slot store precedes the scan, the scan skips the record.
  - Otherwise the scan, and before it the store of a newer `latest`, precede the reload. The reload then sees the newer record and the reader retries.

  Release and acquire alone allow the store-buffering outcome where both sides read the old value, and the reader keeps a record the loop rewrites. That is why all four accesses are SC: one full barrier per take and per publication.
- **Visibility.** The loop's contents writes reach the reader through the SC store and load of `latest`, which include release and acquire. The reader's reads reach the loop's later rewrite through its next slot store, a release that the scan's load acquires.
- **ABA.** A record recycled and republished between the reader's two loads is validated only when its republish has been stored to `latest`. The reader then reads the new contents whole.
- **Pool bound.** At most every slot plus `latest` is occupied, so a pool of slots + 2 always has a free record. The pool grows only while readers first take, never in a steady run. The loop never waits. The reader is lock-free: it retries only when a publication falls between its two loads.

**The listed cases**
- **A take racing a publication:** covered by the Dekker pair above.
- **A device wedged while holding:** its slot pins one record, which stays valid, and the loop uses another. The cost is one table of memory.
- **A device crashed while holding:** the same. The pin lasts until the handle's next take, which may never come. One table per dead handle, never reclaimed. Clearing it at the tail would break a calling-task holder of `latest(handle)`.
- **A handle detached mid-run:** `detach!` is stopped-sim only (D-244), and its reads stay legal. The slot is never removed from the scan, so they stay safe, an abandoned straggler included. The cost is one atomic load per publication per handle ever attached.
- **The run's end and the next run's start:** the pool and the slots live on the plane across doors. The terminal record stays `latest` until the next door's first publication. `_spawn!`'s refresh of `last_seen` is unchanged. A slot left from the last run keeps its record pinned until the device's first take in the new run. The log's endpoints are owned copies, so a new run shares nothing with the old log.
- **Several tasks staging through the harness writer:** staging touches no snapshot, so nothing changes.
- **A reader on a task that owns no handle:** `latest(sim)` serializes such readers on the one inspection slot under a lock the loop never takes, and each gets an owned copy.
- **A task handed a lent snapshot by its handle's owner:** it is bound by the same handle's lease and must copy.

**Catching misuse cheaply.** Built: the `pooled` flag plus one monotonic load of the handle's slot in `gather(handle, s)` and `peek`. That refuses the common misuse at the reads that take the handle (verified in the new testset and in the probe). What it cannot catch: reads that bypass the handle (`signal(s, …)`, `gather(s, …)`, `s.store` directly), and a misuse inside the window where the record has not yet been recycled. A debug-mode stamp would catch more: a per-record publication counter compared at every read. It is not built.

**What the device author is told:** "A snapshot from `latest(handle)` or `wait_next_snapshot(handle)` is lent to the handle until its next take. Read it, gather it and map it inside that window. To keep it, or to hand it to another task (a render thread), `copy(snapshot)`. Using one past its lease reads a newer boundary, possibly half-written. The handle's `gather` and `peek` refuse it as `DeviceContractMismatch(:released_snapshot)`."

**What breaks in `test/` by design, and what I changed**
- `test_diagnostics.jl`, "a quiet publication allocates the capture, the status vector and the snapshot": renamed "a quiet publication allocates nothing (§11.8, §11.2, D-241)". It now asserts `@allocations(publish!) == 0` after one warm publish that grows the pool.
- `test_diagnostics.jl`: a rendering assertion added for `:released_snapshot`.
- `test_log.jl`, "the log allocates nothing beyond publication" (logged == unlogged, measured as 928416 vs 416): renamed "the log costs one owned copy per retained boundary, and nothing more". It asserts `unlogged_bytes < 1000` and `logged - unlogged == 1000 * allocated_bytes(copy, latest(sim))`.
- `test_devices.jl:334`, `wait_next_snapshot(handle) === latest(sim)`: now `snapshot.pooled && snapshot.boundary == latest(sim).boundary`.
- `test_devices.jl:1178`, `latest(handle) === latest(sim)`: now compares boundaries.
- `test_devices.jl`: a new testset, "a lent snapshot holds until its handle's next take, and the handle's reads refuse it after (§11.2, §11.6)". It covers a lease held across five `step!` frames, the refusal after the next take, an owned snapshot never refused and stable across calls, and `copy` outliving later publications.
- `test_stepper.jl` gate 4: the pins `frame! == 2 * publish_bytes` read 0 == 2272. The publish bytes there were the pool's growth. Each now asserts that `publish!` and the localizing `frame!` both allocate 0.

Identity assertions that still hold unchanged, thanks to the `copied` cache: `test_log.jl:36` `snapshots[end] === latest(sim)`, `test_lifecycle` 66, 145 and 564, `test_conditions` 283, `test_linearize` 374, `test_trace` 1794.

**What D-023 becomes, and the spec text**
- **D-023 Position:** "Publication rewrites a pooled snapshot that neither `latest` nor any reader's hazard slot names, then stores `latest` (SC). Readers take through a slot. A published snapshot is never written while a reader holds it: a device holds the snapshot of its handle's last take until that handle's next take, and every other holder holds an owned copy that nothing writes again. The log retains owned copies."
- **The rejected line:** "Preallocated snapshot rings" leaves Rejected. A new entry records why it now wins: at 10k cells and 1 kHz, 84 MB/s of garbage is the only trigger of collections in a deviceless paced run. The new entry records as rejected "GC reclamation, allocate per boundary" and "an explicit release call".
- **§11.1, "Every handoff…":** the GC stays the reclamation mechanism for the staging cells. Snapshots are reclaimed by the loop's pool against one hazard slot per reader. That is the hazard-pointer scheme the paragraph says the GC dissolves, here with a single reader slot per handle and a frozen roster, so the scan is bounded and the loop never waits.
- **§11.2, "The snapshot and its publication":** "builds each snapshot in private memory" becomes "rewrites a pooled snapshot no reader holds". "work with an immutable, coherent world for as long as they like" becomes "until their handle's next take, or for ever on an owned copy". "The binding rule" gets the restated form above. The `latest(sim)` sentence: "an inspection read returning an owned copy, the same object until the next publication".
- **§11.2, "The log":** "The log is a vector of retained snapshot references … zero extra copies … Preallocated snapshot buffers are rejected" becomes "The log retains one owned copy per retained boundary. Unlogged boundaries allocate nothing."
- **§12.3:** add that the snapshot `wait_next_snapshot` returns is the handle's take, lent until the next. "A front end … may read `latest` at each render" becomes "… `latest(handle)` …". The publication order is unchanged; the store of `latest` is now SC.
- **Glossary:** "snapshot (the immutable per-boundary publication)" changes in many places, §12.4(1) among them.

## 7. Hazards and what I did not check

- **The full gate** was not run (forbidden). The `sim.jl` and `store.jl` row routes to all of it, so library, build, precompile and the examples are untested.
- **Pinned memory:** each crashed, wedged or idle handle pins one table, and the pool's ceiling is (handles ever attached + 3) tables. An attach/detach churn in a long session grows `hazards` by one slot per attach, never pruned. A tiny object, but one more atomic load per publication.
- **Several tasks sharing one handle** end each other's leases. The contract says so, but it is a new trap for GUI code that waits on one task and renders on another.
- **Mutable `Snapshot`:** `==` and `hash` are now by identity. A user comparing two owned copies by value gets `false` where an immutable snapshot used to compare its fields with its vector fields by identity, which was effectively `false` too.
- **`latest(sim)` costs** one table copy per new boundary, under a lock shared by handle-less readers. A user polling it at 1 kHz brings back today's garbage rate.
- **Lateness** under contention (series B) shows multi-millisecond stalls with gcs = 0, the machine's own stalls common.md describes. I did not repeat series B on a quiet machine.
- **Not run:** 250 Hz, `busy=0.8`, `safepoint=off`, Linux, Windows.
- **Memory model:** the argument relies on Julia's `:sequentially_consistent` atomics forming a single total order on aarch64 and x86. That is reasoned, not proven. The race probe shows only that this machine (aarch64) exhibits no violation in about 200k takes. The `copied` field and the store and status fields are plain non-atomic fields protected only by that argument.
- **Docstrings:** the ones noted in section 2 are stale. `pending.md` and the spec are not touched.
- **Leftover:** `_writer_status` still allocates `recent` vectors when diagnostics flow, as the brief expects.

## 8. What landing it would take

- **Code:** about 250 lines net across `dataplane.jl`, `sim.jl`, `devices.jl`, `roster.jl`, `store.jl` and `diagnostics.jl`, plus about 40 lines of tests. Also the stale docstrings, `docs/src` wording on snapshots, a `docstring_rules` pass on `Snapshot`, `latest`, `wait_next_snapshot`, `copy(::Snapshot)` (new public method) and `gather`/`peek`, and the full gate.
- **Spec and log:** §11.1's handoff rule, §11.2's publication, binding-rule and log paragraphs, §12.3, the glossary entries and §12.4(1)'s wording. A new log entry that supersedes D-023's position and moves "preallocated rings" from rejected to adopted.
- **Rulings the user must make:**
  1. Accept the lease contract: lent until the next take, no release call, with `copy` to keep.
  2. Keep `latest(sim)` returning owned copies, with identity stable between publications.
  3. Accept `Snapshot` turning mutable.
  4. Accept the new `DeviceContractMismatch` reason. Its D-244 analogue: refusing at `gather` and `peek` only.
  5. Keep slots forever after detach, or prune them with an SC handshake at `detach!`.
  6. The log keeps paying one copy per retained boundary until the sibling's column log lands.
- **Inspector impact:** no name it calls changes and the descriptor is untouched, so no pin bump appears needed. I grepped and verified it calls no snapshot API.
