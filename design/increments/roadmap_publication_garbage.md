# Roadmap: publication's garbage

The analysis `pending.md`'s bullet called for is done (§9.8, §10.7, §11.2,
D-269): `../reports/20261211_publication_garbage/report.md`, at `327a54d9`.
This file holds what follows from it: the plan, the rulings each step
needs, and what stays open. The findings and the figures live in the
report.

## What the analysis found

- The log causes the pauses that break deadlines. Retained snapshots are
  promoted, and full collections of 10 to 14 ms follow at any slack.
  Publication's short-lived garbage costs young pauses of 0.15 to 0.35 ms,
  which fit half a frame of slack at 1 kHz (report, sections 2 and 3).
- A young pause costs the same whatever is pending, and about as much as
  a 200 µs tolerance. Scheduling collections places pauses and cannot
  shorten them, so the run has to stop producing garbage (sections 3.2 and
  4.1).
- Two prototypes together remove every collection from a paced run with
  quiet devices, the whole table logged: B, a log in rows of bits types,
  and C, publication into pooled snapshots. The combined tree passes the
  full gate (sections 4.4 and 5).

## The plan

Each step is a ruling, landed docs first, then an increment built from its
prototype's patch in `../reports/20261211_publication_garbage/patches/`.
The prototypes' worktrees are kept under
`../Redstone.jl-worktrees/publication_garbage/` until the rulings land.

An audit of the signal machinery on 2026-12-12,
`../reports/20261212_signal_machinery/report.md`, proposes changes ahead of
both steps and inside each. They are entered below by its section numbers
as "the audit". Each is proposed and none is ruled, the work ahead of
step 1 apart.

Ahead of step 1, in this order, each commit its own. The user agreed to the
list and its order on 2026-12-13. Two of the audit's proposals moved out of
it. The second copy function arrives with C, and the log's name is ruled
with B.

1. The signal table's names (the audit, section 3.6), ruled on 2026-12-13.
   The code takes the spec's words. The glossary gives "store", "bundle"
   and "buffer" one meaning each, and the code uses all three for the
   signal table in another. The mapping:
   - `Executor.store`, `Chunk.store`, `Snapshot.store` and the parameter
     `store` become `table`, as `ModelState.table` already is.
   - `StoreBundle` becomes `SignalTable`. Its field `stores` becomes
     `blocks`, §9.7's word for one element type's storage.
   - `capture_stores` becomes `capture_table`.
   - `store.jl` and `test_store.jl` become `table.jl` and `test_table.jl`.
   - Every name in the glossary's sense stays, `sstores`, `StoreRead` and
     the diagnostics' `store::Symbol` among them. So does the payload
     `what = :store` of `CheckpointMismatch`, which is public.

   Rejected: no rename, and a rename of the fields and the type alone,
   which leaves two words for one thing. The costs:
   - About 115 lines of `src/` and 25 of `test/`, by a classified grep and
     not an exact count. The audit's 72 are field reads. The executor also
     passes the table as a parameter, and its generators quote the name.
   - The examples `capture_stores` and `store.jl` in
     `../rules/code_rules.md`.
   - The prototypes' patches, which stop applying. `b_flat_log.patch`
     spells these names on 29 lines and `d_combined.patch` on 55. B is
     mostly rewritten, so the cost falls on C, which is then ported by
     hand.
2. `CellStore` is removed, as the notes under step 1 say.
3. `Snapshot` drops its scalar parameter (section 3.5). A snapshot is built
   at one site, always with `Float64`. `Checkpoint` has no scalar parameter
   for the same reason.
4. The rename, as ruled in 1.
5. `CheckpointMismatch`'s arm `what = :store` becomes `:layout`, agreed on
   2026-12-13. It does not gate step 1. The arm reports any item of the
   fingerprint apart from the root-input faces: a store's type, and also
   the cell-size list, a cell's address or type, the component-path list
   and the event list. `name` keeps its values. The check compares
   `ModelState.layout`, and the glossary calls the fingerprint "the
   structural layout". The payload is public, so the change lands docs
   first: Appendix C's entry and the glossary's "store layout", then the
   code. Rejected: no change, and a split of the arm by kind, which adds
   arms where `name` already tells the items apart. The `port.` prefix in
   `name` stays, as the deployment arm's `scope.` does.

1. **B, the log.** The larger gain, and the smaller change of contract. It
   revises D-023's "log = retained snapshot references" and D-137's
   mechanism sketch (D-368). The rulings:
   - The log copies each retained boundary into rows, and `logged` builds
     its snapshots on call.
   - `log` takes a read set. What `logged` does under a selection, whether
     `series` matches exact cells only or also leaves of a logged port, and
     whether a selected log keeps any status. The audit proposes one
     storage for the whole table and for a selection (section 3.1), in
     place of the prototype's second kind of rows:
     - The log keeps, per leaf eltype, the ranges of the live buffer it
       copies. The whole table is one range. A boundary's write is one
       `copyto!` per range. `series` resolves a read against the build as
       today and translates its address into the log's narrower table.
     - A leaf of a logged port then reads, which answers the question
       above. Whether a selected log keeps status becomes a choice, since
       the storage has a place for it.
     - The prototype's selection compiles at the door for each new set of
       labels: 123 ms the first time, and 53 ms for the same cell under a
       new label. The proposed log's type depends on the model's leaf
       eltypes alone.
     - The audit's probe `subtable_log.jl` ran the proposal on ports of
       mixed leaves, for the whole table and for a selection. Not measured:
       the cost of publication under a selection of many scattered cells.
     - The selection is then no longer built from the prototype's patch.
   - Whether the terminal endpoint is a copy. The prototype copies every
     boundary into a slot, retained or not, so that the log always holds
     the newest. The audit proposes to read it from `latest` (section 3.2):
     - `logged` and `series` run on a stopped simulation, where `latest` is
       the run's terminal boundary. The log then copies retained boundaries
       only, and `logged(sim)[end] === latest(sim)` holds again.
     - It rests on one invariant that is reasoned and not tested: when the
       log has a first entry, `latest` belongs to the same run. A door that
       fails before boundary zero and a `replay!` that joins a trajectory
       are the cases to test.
   - The memory policy: every row reserved at the door inside Julia's
     accounting, as built, a reservation outside it by `Mmap`, or commit in
     pieces. Two more options came up on 2026-12-12, after the report.
     Neither is prototyped or measured.
     - Write every row once at the door. A run that cannot fit then fails
       before it starts, and no frame pays for a row's first touch, which
       agent B measured at up to 6.2 ms
       (`../reports/20261211_publication_garbage/prototypes/b_flat_log.md`,
       section 4). The door gets slower, and the run holds its full memory
       from the first frame.
     - Pin the pages with `mlock`, so that the system never swaps out a row
       that thinning will write again.

     Both answer a hazard that is reasoned and not checked. A reservation
     takes addresses and no memory. If memory runs short mid-run, a row's
     write stalls the loop or the system kills the process, with no exception
     for Julia to catch.
   - Whether `logged` may cost a full copy of the log, or becomes lazy or
     windowed. A reading from 2026-12-12, after the report, with nothing
     built. Under B `series` and `show` no longer call `logged`. Three uses
     still want whole snapshots:
     - The status history, which no read set selects.
     - The comparison of two runs cell by cell, as the replay and restore
       tests make it.
     - The inspection of one boundary after a run, or its hand-off to code
       written for `latest(sim)`.

     Each wants one row, or one row at a time, and none wants every row
     alive at once. An accessor by index, or an iterator that rebuilds a row
     per step, would serve all three at one row's copy each. A row is
     overwritten once the run continues
     (`../reports/20261211_publication_garbage/prototypes/b_flat_log.md`,
     section 7). A lazy form therefore copies each row on access and checks
     the lifecycle at each access, where `logged` checks it once at the
     call. The audit adds that `signal` and `gather` on a snapshot use its
     table and its build alone, so a row read in place as a bundle of
     column views needs no new read code.
   - Whether the door warns of a large log. The question came up on
     2026-12-12, after the report, and nothing is built. Under B a row's
     size is exact at the door (`_row_bytes` in the patch), so the
     reservation is known before the first frame. §11.2's "a count, not a
     memory budget" rests on a snapshot's bytes being fuzzy (D-137, D-368),
     which no longer holds for the log. The options:
     - An advisory when the reservation passes a set fraction of
       `Sys.total_memory()`, a warning of `ThreadBudget`'s kind (D-027),
       raised once at the door. It names the figure and the three ways out:
       a smaller `log_max`, a selection, and `log = false`. A fixed figure
       and `Sys.free_memory()` are the other measures it could compare
       against.
     - The reserved and used figures on the simulation's `show` line,
       whatever their size.
     - A refusal when the reservation exceeds total memory. It goes past
       "a warning and a sizing rule, never a hard error", and it matters
       most if every row is written at the door.
     - A default bound derived from a byte budget in place of the fixed
       65 536, which reopens D-137 and D-368.

     Recommended: the advisory against total memory and the `show` line,
     with the default left fixed.
   - The log's name. `SnapshotLog` holds no snapshot once the first ruling
     above lands (the audit, section 3.6). Until then the name is exact.
     What the log holds under a selection bears on the choice. The
     increment writes the new name with the renaming of rows to columns,
     which rewrites the same lines.

   Notes for building the increment, from 2026-12-12:
   - The cells' pages become one `Matrix{T}` per leaf eltype, cells ×
     boundaries, in place of the prototype's flat vector with hand-written
     offsets. A boundary's leaves are then a column and a leaf's history a
     row. Every array in the log has the slot as its last index, as the
     writers' matrix already does. `series` reads in place through a
     `StoreBundle` of column views at the cell's own address, which retires
     `_row_addr`.
   - `CellStore` is removed first, in a commit of its own ahead of the
     increment. The user approved the removal on 2026-12-12. `CellStore`
     is a one-field wrapper that nothing dispatches on, left from the
     kernel prototype (`a9f52a4c`), where the reads were its methods. Its
     `buffer::Vector{T}` is what keeps a column view out of a bundle:
     `CellStore(view)` is refused, and `CellStore{T}(view)` copies the
     column. Without it a bundle holds its arrays directly, a `Vector` for
     the live table and a view for a column of the log, and `gather_cell`
     reads either. The removal touches six lines in `src/` beside the
     definition and its docstring, and ten in `test/`.
   - A check read one `Float64` cell through the real `gather_cell` from a
     matrix of 10 240 × 2000, at a shifted address in a flat vector and
     through a column view held in a sibling wrapper. The two agreed in
     value and in allocation. They took 5.2 and 5.7 µs for 2000 reads, and
     6.0 and 3.9 ms for the first call, compilation included. The read is
     inlined into its caller, so neither form reuses a compiled body. The
     script is `../reports/20261212_signal_machinery/probes/matrix_pages.jl`.
     It ran neither the view read without `CellStore` nor a port of mixed
     leaves. The audit's `subtable_log.jl` has since run both.
   - If `CellStore` stays, two forms serve the matrix. A sibling type whose
     buffer may be a view retires `_row_addr`. `CellStore(vec(matrix))`
     shares the matrix's memory, adds no type and keeps `_row_addr`.
   - The names follow the layout. The prototype calls a boundary's data a
     row (`TableRows`, `rows_per_page`, `_write_row!`) and stores it as a
     column. This file and the report say "rows" in the prototype's sense.
   - Two smaller points from the audit (section 3.7). One page struct holds
     the four arrays the prototype indexes in parallel. The heartbeat stays
     a `Union{Nothing,Float64}`, which an array stores inline and free of
     pointers, so the prototype's `NaN` code is not needed.
   - B needs no second copy function. Under the audit's section 3.1 the
     log's write is its own loop over runs. `logged`'s rebuilt snapshot
     calls `capture_stores` on a bundle of column views. `capture_stores`
     rebuilds with the source's named-tuple type today, which would be the
     views' type. It then rebuilds by the bundle's keys. Reasoned from
     `store.jl`, not run.
2. **C, publication.** It removes the last per-frame garbage of a quiet
   run. It rewrites D-023's binding rule and moves "preallocated snapshot
   rings" from rejected to adopted. The rulings:
   - The lease: a snapshot a device takes is lent until that handle's next
     take, `copy` keeps one, and there is no release call.
   - The binding rule: a published snapshot is never written while a
     reader holds it, enforced by the hazard protocol and no longer by the
     compiler.
   - `latest(sim)` returns an owned copy, and `Snapshot` turns mutable.
   - Whether a hazard slot outlives `detach!` (D-244), and what a dead
     handle's pinned table is worth.

   Notes for building the increment, from the audit:
   - Two copy functions serve every holder of the table (section 3.4).
     `capture_stores` makes fresh vectors, and a new `capture_stores!`
     copies between two bundles. It arrives here, with publication into a
     pooled record as its second caller. Before C its one caller would be
     the restore in `checkpoint.jl`, whose loop is one line once `CellStore`
     is gone. That loop and the prototype's copier then go. The name calls
     a restore a capture, and it follows the ruling on `store`.
   - The source is `d_combined.patch` less A, and not `c_leased.patch`
     (section 3.7). C's own patch carries code that let the log hold a
     snapshot, which has no reader once B has landed.
   - The holder of the published snapshot and the hazard slot take the
     run's concrete snapshot type (section 3.3). The holder's field is
     abstract today, so a device's take-then-gather dispatches dynamically
     and allocates: 80 B and 61 ns a pass, against 0 B and 28 ns with the
     type known, by the audit's probe `device_gather_box.jl`. A handle's
     type then carries the model's table type. The compile cost of an
     attach is not measured, and the specialization pins in `test_build.jl`
     and the bound in `test_precompile.jl` are to be checked.
3. **Whatever is ruled on B and C**, two spec corrections from prototype A,
   which is not landed:
   - §9.8's sentence that a scheduled `GC.gc(false)` moves collection out
     of the critical path does not hold at this tolerance.
   - The collector's switch is per thread, so a gate around a frame needs a
     pinned task, against §12.2's "no sticky tasks" (D-027).

## Open after both

- **Device-side garbage.** What remains once B and C land. The framework's
  share is staging's rebuild of every batch (`_normalize`) and the boxing
  of a device's gather, which the typed holder noted under step 2 would
  end. The larger share is a device's own work, which a
  guide note for device authors addresses, and for a bridge an encoding in
  another process.
- **Diagnostic records.** A report copies its writer's ring, so a
  diagnostic reported every frame allocates a record a frame, as a run held
  at the step floor does through `StepFloor`. Neither prototype changes it.
  The finding is in item 3 of `roadmap_test_suite.md`.
- **Linux.** Nothing was measured there. The baseline and the combined tree
  are measured again on a Linux host before the release notes claim a
  figure.
- **A process split of the loop** stays a paper idea, beside D-400.
