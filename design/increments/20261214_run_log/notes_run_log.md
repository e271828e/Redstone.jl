# The run log: the increment's notes

Step 1 of `../roadmap_publication_garbage.md`, whose nine decisions are the
specification. The prototype is the implementation, so this file becomes the
record and there is no brief. It is in progress.

## State

- The worktree is `../Redstone.jl-worktrees/run_log/wt`, from `509b54f7`,
  with two commits. `aae6520b` is the readers, 13 471 assertions. `14e65e96`
  is the storage, 13 522. The examples pass on both.
- The prototyper reported near its context stop, and a successor took the
  round below. `376042e6` is its commit over the storage, 13 539 assertions
  and the examples. It is folded into the storage commit at landing. The two
  rulings on its report follow as one more commit.
- The change to the doors' order lands first, as D-527 from another session,
  and the commits are rebased over it. The log's own entries start at D-528.
  What the rebase meets is in `run_log/rebase_notes.txt`.

## Rulings of the readings round, 2026-12-16

- **A door collects past a limit.** Decision 5 has a door release the last
  log of its own simulation. A simulation that is dropped, as in a sweep,
  leaves its log to the collector, which does not see mapped memory, and a
  quiet run no longer brings the full collection that would find it. The
  package counts the bytes that unreleased logs reserve. When a door's new
  reservation would take them past one half of `Sys.total_memory()`, the door
  runs `GC.gc()` first, outside any loop of its own.
  - Measured by `probes/dropped_control.jl`, output beside it. Eight
    simulations dropped in turn take the process from 321 to 3513 MB, where
    the old log levels at 1330 MB. With a collection ahead of each it levels
    at 797 MB. A collection took 11 to 40 ms.
  - Resident memory hides the growth on macOS, which compresses the pages.
    The probe reads the process's footprint.
  - The cost: a collection stops every thread, so another paced simulation
    of the process can miss a deadline when it runs.
  - Rejected: documentation alone, which leaves a trap in every sweep.
    Rejected: memory the collector counts, as decision 5 has it.
- **Accepted as built.** A refused reservation is
  `ArgumentInvalid(call = door, reason = :reservation, argument = :log_max)`,
  with the old run intact. A finite log is one page, its index lists mapped
  too. The mappings are private. `StatusSeries` has a `show`.
- **The reset follows the install.** A door's order is the checks, the
  reservation with its collection, the install of the run with the release of
  the old log and the advisory, the reset of the accounts and the staging
  cells, the model's door, and the mark that the run opened. It is agreed
  with the session that changes the doors, and the user confirmed it there.
  The reset came first only because the code had it so.
- **A page refused mid-run under `log_max = Inf` ends the run `errored`**,
  as built, and the docstring says so. `series` and `status_series` read what
  was logged. Rejected: a warning with the log frozen or thinned, which adds
  a second retention policy and a diagnostic for a rare case. `Inf` is the
  explicit opt-out, and a finite bound reserves everything at the door.
- **The `LogMemory` test's door half is skipped on Windows**, where it would
  commit about half of memory at once. The threshold is tested on every
  system with a small total. Rejected: a test-only override of the total, and
  no change.
- **`Series` prints "boundaries"** in place of "snapshots", by decision 7.
- **A new selection's compile cost at a door**, 58 ms, gets one bounded
  attempt, and is accepted if that fails.
- **The fourth accepting figure's tolerance.** The median collection count
  with the log on is within 15% of the log-off median, and the live heap
  within 20 MB, both sides with the same device.

## Findings

- The 48 to 80 B a frame that the run log adds over the old tree are the
  fifteenth counter of `KindCounts` in the published status. A vector of
  `WriterStatus` grows by 48 B for two writers and by 80 B for three or four
  (`probes/status_bytes.jl`). The log allocates nothing in the loop.
- The harness's GUI stand-in read `snapshot.store`, renamed `table` at
  `a64b005d`, and crashed at its first render, so the first paced matrix is
  void. The harness is fixed, and a crashed device now fails the run.
- `Mmap` attaches its finalizer to an array's `Memory`. `finalize(array)`
  runs none, so the first storage commit released nothing. `_release!` now
  finalizes `array.ref.mem`, and a test reads the mapped bytes at each door.
- A new selection costs 5.5 to 5.9 ms at a door, from 58 ms.
- `series` of one 64-wide port over 65 537 boundaries takes 11.6 ms at the
  median, where the old tree takes 16.1 ms.
- The eight dropped simulations level at 744 MB under `376042e6`.

## The accepting figures

Measured on 2026-12-16 at `376042e6`, 48 paced runs of 20 s at 10 240 cells
and 1 kHz, three repeats, on a shared machine whose lateness is not read.

1. The gate and the examples pass.
2. No full collection ran in any row. The old tree has 3 to 7 with the log on.
3. `log!` allocates 0 B at every configuration under a finite bound.
4. The median collections with the log on and off, and the live heaps, are
   321 and 324 with 42 and 39 MB under `log=on` and the GUI stand-in, 322 and
   321 with 41 and 41 MB under the small bound, and 407 and 409 with 42 and
   39 MB with churn added.

Reported: a run that reports at every boundary has 252 collections with the
status log on and 326 with it off, at the median, none full, and longest
pauses of 0.81 and 0.25 ms.
