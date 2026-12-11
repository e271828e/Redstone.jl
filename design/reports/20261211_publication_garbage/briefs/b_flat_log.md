# Prototype B: a log the collector does not trace

Read `common.md` first. Your worktree is `wt_flat_log`.

## The idea

Today the log retains the published snapshot objects by reference (§11.2,
D-023, D-137). A retained snapshot survives its first collections and is
promoted to the old generation. When the log later thins it, only a full
collection frees it. The baseline in `common.md` shows the result: with the
log on, pauses of tens of milliseconds and forgiven debt.

The prototype stores what the log retains in plain vectors of bits types,
which the collector neither scans nor frees during a run. It also lets the
user choose which signals are logged. The user has said that per-signal
logging is acceptable and desirable, and that `logged` may build its
snapshots on call.

## Build

- **The switch takes a selection.** `log = true` logs the whole table as
  today, `log = false` nothing, and `log = <read set>` only the read set's
  entries, the value `reads(...)` builds (§14.4, §14.7). The four recording
  keywords are on `init!`, `overlay!`, `restore!` and `replay!`
  (`src/sim.jl`, `_check_recording` at 670).
- **Storage.** For a selection, one typed vector per labeled entry, filled
  by a reader compiled once when the run is built. For the whole table, one
  block per store eltype of the bundle (`src/store.jl` 15-31). Rows are
  copied at publication, on the loop's task (`publish!`, `src/sim.jl`
  2835-2855, and `log!`, `src/dataplane.jl` 758-800).
- **§11.2's three guarantees stay normative.** The retained count never
  exceeds `log_max`, coverage is global at the effective stride
  `log_every · 2^k`, and the two endpoints are kept unconditionally and
  outside the bound. Thinning now moves rows in place. Keep the loop's work
  per retained append bounded.
- **The readers.** `series(sim, read_set)` (`src/sim.jl` 3008) reads the
  columns. `logged(sim)` (2930) returns snapshots built on call from a
  whole-table log. Decide what each does on a selected log and report the
  choice: a selected log cannot rebuild a whole table, and a read set asked
  of `series` may name a signal the selection left out. `show` reads the
  log too (`src/show.jl` 548).
- **The status.** Each snapshot carries a `FrameworkStatus`
  (`src/dataplane.jl` 255-320, §11.8). The log's snapshots keep the
  monotone `totals`, and the terminal snapshot keeps the run's final
  counters. Decide how the log keeps the status without retaining one heap
  object per boundary, and say what a rebuilt snapshot's `recent` holds.
- **Memory.** The whole table of 10240 cells at the default bound of 65536
  rows is 5.4 GB, today as well. Say how the storage is committed, up front
  or in pieces, and what a piece's first touch costs inside a frame. A
  selection of a few signals should cost almost nothing.
- **Store eltypes that are not bits types.** A model with field handles
  (§4.4, §9.8) has reference cells. Handle them or state the limit.

Publication itself stays as it is: one snapshot per boundary, dying young.
Another prototype recycles snapshots, and yours must not depend on the log
holding a published snapshot.

## Measure

With the harness, at `seconds=20` so that `log=small` thins several times,
against the untouched tree (`/Users/miguel/.julia/dev/Redstone.jl`,
read-only) under the same keys:

- `device=gui log=on` and `device=gui log=small`, at `hz=1000` and
  `hz=250`. The aim is no full collection and pauses as under `log=off`.
- The same with a selection, as in
  `init:log='reads(q = get_output("stamp", :q))'`.
- What `publish!` costs in time with and without the log's copy, per frame,
  at 10240 cells.
- `series` and `logged` after a run: time and allocation, against today's.

## Report in particular

- The storage layout as built and the thinning's invariant.
- The choices on `series`, `logged` and the status under a selection.
- What D-023's "log = retained snapshot references" becomes, and what the
  spec would say (§9.8, §11.2), in a few lines.
