# The run log: the increment's notes

Step 1 of `../roadmap_publication_garbage.md`, whose nine decisions are the
specification. The prototype is the implementation, so this file becomes the
record and there is no brief. It is in progress.

## State

- The worktree is `../Redstone.jl-worktrees/run_log/wt`, from `509b54f7`,
  with two commits. `aae6520b` is the readers, 13 471 assertions. `14e65e96`
  is the storage, 13 522. The examples pass on both.
- The prototyper reported near its context stop. A successor takes the
  round below from `run_log/notes_prototype.md`.
- Another session's change to `frame!` lands first, and the patches are
  rebased onto it.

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
- The harness's GUI stand-in reads `snapshot.store`, renamed `table` at
  `a64b005d`, and crashes at its first render. The first paced matrix ran
  three of its five configurations without it, so figures 2 and 4 are
  measured again.
