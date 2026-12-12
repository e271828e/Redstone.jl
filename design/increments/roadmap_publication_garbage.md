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

1. **B, the log.** The larger gain, and the smaller change of contract. It
   revises D-023's "log = retained snapshot references" and D-137's
   mechanism sketch (D-368). The rulings:
   - The log copies each retained boundary into rows, and `logged` builds
     its snapshots on call.
   - `log` takes a read set. What `logged` does under a selection, whether
     `series` matches exact cells only or also leaves of a logged port, and
     whether a selected log keeps any status.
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
     call.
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

   Notes for building the increment, from 2026-12-12:
   - The cells' pages become one `Matrix{T}` per leaf eltype, cells ×
     boundaries, in place of the prototype's flat vector with hand-written
     offsets. A boundary's leaves are then a column and a leaf's history a
     row. Every array in the log has the slot as its last index, as the
     writers' matrix already does. `series` reads in place through a
     `StoreBundle` of column views at the cell's own address, which retires
     `_row_addr`.
   - `CellStore` is removed first, in a commit of its own ahead of the
     increment. The removal is proposed and not yet approved. `CellStore`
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
     view read without `CellStore` was not run, nor a port of mixed leaves.
     The script is not in the repo.
   - If `CellStore` stays, two forms serve the matrix. A sibling type whose
     buffer may be a view retires `_row_addr`. `CellStore(vec(matrix))`
     shares the matrix's memory, adds no type and keeps `_row_addr`.
   - The names follow the layout. The prototype calls a boundary's data a
     row (`TableRows`, `rows_per_page`, `_write_row!`) and stores it as a
     column. This file and the report say "rows" in the prototype's sense.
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
3. **Whatever is ruled on B and C**, two spec corrections from prototype A,
   which is not landed:
   - §9.8's sentence that a scheduled `GC.gc(false)` moves collection out
     of the critical path does not hold at this tolerance.
   - The collector's switch is per thread, so a gate around a frame needs a
     pinned task, against §12.2's "no sticky tasks" (D-027).

## Open after both

- **Device-side garbage.** What remains once B and C land. The framework's
  share is staging's rebuild of every batch (`_normalize`) and the boxing
  of a device's gather. The larger share is a device's own work, which a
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
