# The run log: the increment's notes

Step 1 of `../roadmap_publication_garbage.md`, whose nine decisions are the
specification. The prototype is the implementation, so this file is the record
and there is no brief.

## State, 2026-12-16

The increment is four commits, the design text, this record, the readers and
the storage. The storage commit holds both reviews' fixes and the ruling on
who unmaps a log, so no commit has the crash of a read beside a door. The crash
at exit with a run on another thread stays open on Windows. The gate passes with
13 626 assertions, the examples with 344, and the docs build is clean. CI ran the
gate on Linux and on Windows at `4c0bf2c4`, and both pass. Linux runs the same
assertions, and Windows 7 fewer, the three testsets that skip it.

The hashes below are of the worktrees' commits, which the four replace. The
patches are the prototype's, and `candidate_collector_unmaps.patch` is the
ruled candidate before it was folded in.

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

Two rows were run again on `5d82569a` (`harness/paced_r4.txt`). The log on and
off gave 321 and 326 collections, none full, and heaps of 27 and 38 MB.

## The shape built

- `RunLog` (`src/dataplane.jl`) holds the ranges of the live table it copies,
  one matrix of leaves by boundaries per leaf eltype, the stamps, the pacer's
  records, a matrix of the writers' numbers, and a heap table of the
  diagnostics by slot. The thinning moves slot numbers.
- A finite log is one page, reserved by `_reserve_log` (`src/sim.jl`), which
  collects first when the other logs hold too much. Under `Inf` a page is
  64 MiB, and the first is mapped at boundary zero.
- `_open_run!` installs the run, releases the old log and reports the
  advisory. It is the one place where a door assigns `sim.run`.
- `LOG_MAPPED` counts the mapped bytes. It falls by a finalizer on each
  array's `Memory`, so a release and a collection count down alike, once.
- After a throw inside a door, `series` and `status_series` read the unopened
  run's log, empty or with boundary zero alone. The old log is released and
  out of reach.

## What the tests pin

`probes/mutants_c2.py` and `probes/mutants_r2.py` apply each mutant alone. All
go red on the rebased tree. The readers commit has three more, a cell, a stamp
and a boundary changed on the reference side of the comparisons, and each
turned all 36 comparison sites red.

| property | mutant |
|---|---|
| the thinning follows §11.2's sketch at every boundary | a wrong slot kept |
| a selection logs whole cells | the leaf's span alone |
| the two readers share their stamps | the frame in the boundary's place |
| `:not_logged` is collected with its candidates | the address untranslated |
| `:disabled` | the check dropped |
| a refused reservation leaves the old run | the release ahead of the reservation |
| a refused reservation leaves nothing mapped | a partial page kept |
| a door unmaps the old log | `finalize` on the array; the release skipped; the release after the model's door |
| the mapped bytes are counted | no count; no list of the mapped arrays |
| a door collects past the limit, its own old log aside | no collection; no call; the old log counted; an unsigned total |
| the log allocates nothing in the loop | one allocation a write |
| the advisory, at the door and at its threshold | the report dropped; the comparison changed |
| a new read set compiles no helper | each of two annotations dropped |
| `Series` prints boundaries | the old word |

No test pins the install ahead of the reset, since no user code runs between
them, nor a page refused mid-run, which needs a hook in the code.

## Open points at the review's start

The review closed the first two.

- **A stale advisory.** A door that opens a log past half of memory reports
  `LogMemory` into the loop's cell. If another door replaces that log before
  a frame runs, the next run's first frame drains the report, with the old
  log's figure (`probes/stale_advisory.jl`). The text says the warning is
  raised once per run. Neither the reset nor the install clears the cell,
  since a writer's report made while stopped waits for the first frame.
- `LOG_MAPPED` is a constant of a precompiled module, and the precompile
  workload maps logs. It reads 0 at load today. Nothing guarantees it.
- Neither Linux nor Windows was run. CI has run both since the landing.

## Bookkeeping

The design text lands first, with this record. The two code commits follow,
the second with `docs/src/tutorial/approach.md` and the examples' comments.
The bullet of `pending.md` then names step 2 as next. `Mmap` enters
`Project.toml`, so the root manifest is resolved before any runner, and
`Pkg.test()` runs once. The inspector calls neither `logged` nor the log's
keywords, and no descriptor changes, so no pin bump is owed.

## Out of scope

Publication into pooled snapshots, which is step 2. Device-side garbage.

## The cold review's charter

Read the three commits against the nine decisions, the rulings above and D-528
to D-531, with an open mind on the shape. Empty is acceptable. Look above all
for:

- a path by which any read or write reaches unmapped storage, on any task, a
  throw or an interrupt inside a door included;
- a log counted twice, or never counted down, and whether the precompiled
  image can hold a count other than 0;
- a door that collects where it should not, or a sweep that still grows, read
  through the process's footprint and not its resident memory;
- the moved comparisons of the readers commit, for one weaker than the old;
- a sentence of the spec, the docstrings or the tutorial that the code denies;
- the stale advisory, with the smallest fix.

## The cold review, 2026-12-16

The review of `913f2a93..89cacc8f` passed the gate, the examples,
`Pkg.test()`, the docs build and the battery. Its own oracles for the
thinning, the status log, the selections and the count found no fault in use
from one task. Its probes are in `review/`.

| finding | outcome |
|---|---|
| 1. `series` or `status_series` on one task, during a door on another, reads unmapped pages and crashes the process | ruled, below |
| 2. `exit` with a run on another thread crashes the process, since `Mmap`'s finalizer unmaps under the loop | fixed at `6383dbc1`, except on Windows |
| 3. a sweep of logs well under half of memory grows to half of memory | ruled, below |
| 4. the stale advisory | fixed |
| 5. four mutants of the status log's round trip and the `show` figures survived | tested |
| 6. the precompiled image could carry a count | `__init__` sets it to 0 |
| 7. the reserved figure left out the index lists, and two messages gave advice of no use to a status log | fixed |
| 8. dead code | removed |

The old log of snapshots crashed in neither of the first two cases. The
reviewer checked `6383dbc1` and closed every finding but 1 and 3.

## The ruling on who unmaps a replaced log, 2026-12-16

Findings 1 and 3 are one question. Decision 5 has the door unmap the last
run's log, and a reader that still holds it then reads memory that is gone.
The user ruled four points.

1. **The log stays mapped, and the collector alone unmaps it.** This is the
   candidate, folded into the storage commit. A door never unmaps. The old log
   becomes unreachable at the install, so a reader that holds it keeps it
   alive. After the install a door runs a full collection when the logs have
   mapped a sixteenth of memory beyond what survived the last such collection.
   It takes the place of the release and of the collection at half of memory.
   It changes decision 5, D-530, D-528's reason, §9.8, §12.6 and Appendix B.
2. **Calls on one simulation do not overlap.** The calls made for a running
   simulation are the exception. The rule takes in the roster cases that D-498
   left outside the contract. Rejected: "one simulation, one task", since a
   spawned `run!` is stopped, waited for and read from another task, and
   devices and `stage!` run on tasks of their own. Rejected: the narrower rule
   that only an advance beside a read is excluded, which is harder to state
   and buys two reads at once and a read beside a door.
3. **No detection in the log's readers.** A check of the run's boundary count
   around the copy would cover two of about nineteen calls. It is not complete
   either, since `status_series` looks up a `Dict` that a resize can move
   under it. One claim of the simulation by every call was left open here,
   and the user rejected it later the same day (D-532).
4. **D-530 rests on the collector's count alone.** The collector traces no
   plain array of bits either, and a plain array commits memory at its first
   write too.

| case, at 10 240 cells | release (`6383dbc1`) | candidate (`adf0f56a`) |
|---|---|---|
| one simulation opened 8 times at the default bound | 1.7 ms a door, 631 MB | 10.5 ms a door, 656 MB |
| a sweep of 8 at the default bound, peak | 581 MB | 583 MB |
| a sweep of 10 with logs of 470 MiB, peak | 5026 MB, still growing | 1757 MB |
| 300 small models | no collection | 7 collections of about 10 ms |

No race of seven minutes by the fixer, nor the reviewer's, crashed the
candidate. Its costs:

- Where a log reserves a sixteenth of memory or more, every door collects.
  The pause stops every thread and grows with the user's heap.
- The sixteenth is a judgement, measured on one machine of 16 GB.

Rejected beside the candidate: the release with the rule as text, which keeps
the crash and finding 3, and a lock, which has to cover the start of every
advance and leaves finding 3. Rejected too: the log copied to a plain array
when its run ends. A `step!` leaves the run open, so a sweep that steps is
missed, the copy holds a log of 5.4 GB twice, and the unmapping at the run's
end brings the crash back.

### An advance beside a read

The race probes compared the columns' lengths alone. `plain_vs_mapped/torn.jl`
compares the values with an undisturbed twin's. A read that starts just before
an advance returns values of other boundaries with no error, since thinning
reuses slots. The `BoundsError` is the lesser symptom. The probe aims for the
overlap, so its rates say only that it happens (`torn.out`).

| tree | `log_max` | reads returned | with a wrong value |
|---|---|---|---|
| candidate | 64 | 8927 | 6523 |
| candidate | 4096 | 2546 | 2287 |
| master, the log of snapshots | 64 and 4096 | 7246 | 0 |

`wt_land` does as the candidate does. Master threw 5 `UndefRefError`. With no
overlap every read is right on the three trees. Who unmaps plays no part. The
second point above is the answer.

### Why mapped storage

The user asked whether plain arrays would do. They would remove the count, the
finalizers, the exit guard, the Windows branch and the door's collection.

A pause depends on the garbage found, above all on the count of its objects,
and not on the size of a live array (`plain_vs_mapped/pause.out`). The size
sets how long the collector waits, and so how much garbage it finds. The
comparison, at 1 kHz with the default bound reserved
(`plain_vs_mapped/matrix.txt`), a late frame being more than 200 µs behind:

| case | storage | collections | median pause | longest pause | late frames | worst lateness |
|---|---|---|---|---|---|---|
| step 1, GUI stand-in, 4 runs of 60 s | mapped | 4020 | 0.15 ms | 0.33 ms | 21 | 1.1 ms |
| | plain | 84 | 0.8 ms | 1.27 ms | 188 | 1.1 ms |
| step 2's prototype, GUI and churn, 120 s | mapped | 491 | 0.22 ms | 0.80 ms | 1 | 0.4 ms |
| | plain | 11 | 0.79 ms | 2.5 ms | 52 | 5.0 ms |
| step 2's prototype, GUI at ten times the rate, 240 s | mapped | 134 | 0.47 ms | 1.6 ms | 51 | 1.3 ms |
| | plain | 1 | 32.7 ms | 32.7 ms | 10 | 32.4 ms |

Publication's garbage is a few large arrays and cheap to free. A front end's
is many small objects, and 665 MB of it built up before the one collection of
the last row. That figure is one pause, and step 2's cases ran once each. A
process of another session held a core during the first two runs. All runs log
every 50th boundary, to bound the memory they commit.

With the collector off no frame was late. The process grew by 2.9 GB in 30 s
on step 1's tree, and the collection afterwards took 17 to 25 ms. It is a
script's choice for a short run and no part of `run!`, since the switch is
process-wide and belongs to a thread. A recipe in the docs after step 2 was
suggested to the user and is not ruled.

## The second cold review, 2026-12-16

A fresh reviewer read the storage commit over `69090b5b`, whose gate passed
with 13 625 assertions and whose examples passed. It found no path to unmapped
storage, and the footprint stayed bounded in every sweep. Its findings:

| finding | outcome |
|---|---|
| 1. with the collector switched off, a door past the limit marks dead logs as kept and frees nothing | accepted: they wait one more sixteenth of memory, and the cure is a call into Julia's internals |
| 2. a refused reservation's partial mapping waited for a later door that succeeds | ruled by the user: the door collects before it throws |
| 3. no test that a freed log never raises the mark | tested |
| 4. tests that read the count right after a collection can fail when another thread holds the finalizers, 3 times in 300 beside two busy threads | each read waits for its condition, with a bound |
| 5. the mark's store could race a finalizer on another thread | the mark is stored ahead of the collection |
| 6. the text called the mark what survived, and the code also lowers it | the text corrected |

The collection at a refusal, three refusals at `log_max = 2^40` and then the
door of a fresh simulation at `2^35`:

| | addresses left mapped | the fresh door |
|---|---|---|
| without it | 72, 112, 120 TB | refused |
| with it | 0, 0, 0 TB | opens, 12.75 TB |

The refused log is built in a function of its own, `_mapped_log`, so that no
local of the catching frame keeps it. No test shows that Julia 1.13 needs this.
With the waits, 20 rounds of the log's tests passed beside two tasks that
release a lock without pause, and with bare reads all 20 failed.

Two windows stay open, and both close by themselves. A finalizer on another
thread between the load of the count and the store of the mark leaves the mark
high until the next freed log. A finalizer still running on another thread
when the refusal throws frees its part a moment later.

The rule on overlapping calls is stated in the docstring of `Simulation` and
owed to the user guide, on its bullet of `pending.md`. Rejected: a sentence in
the feature list of `README.md`, where a restriction few readers meet has no
place.

The reviewer then checked the fixes and closed findings 2 to 6. It sent real
interrupts to the doors, and two faults remain. Neither comes from the fixes.
Its probes are in `review2/`.

- An interrupt inside `_mapped`, after the mapping and before its finalizer is
  registered, loses that array's addresses for the life of the process. It is
  rare at a valid door, 0.5 MB at each hit seen, and the memory was never
  written. In a tight loop of refusals at `2^40`, 9 of 199 interrupts hit it
  and filled 120 TB of addresses. With `disable_sigint` around `_mapped`, about
  500 interrupts lost nothing.
- Julia can break when many interrupts meet `GC.gc()`. With about 200 sent to a
  process whose doors collected without pause, 2 unmasked processes of about 25
  stopped running finalizers on the main thread, for a cause not found. Others
  hung, and the three stacks read were deadlocked in Julia's safepoint code.
  Masking the collection did not prevent the hangs.

## Beside the ruling

The storage commit also takes what the review of the first fixes left.

- `__init__` resets `LOG_EXITING`, and the count rises before the finalizer
  that lowers it is registered.
- A test asks the system, by `msync`, whether a collected log is unmapped.
  Windows has no such check.
- The simulation's `show` counts the retained boundaries from the log's
  counters. It built the list of slots, and under `log_max = Inf` a run that
  started during the display made it throw a `BoundsError`, 12 times in 8
  million (`plain_vs_mapped/show_inf.jl`). It threw none in 48 million since.

## Found beside the increment

Neither is this increment's. The first was a bullet of `pending.md`, cured by
D-535.

- With one default thread and an unpaced run without devices on a spawned task,
  `exit` hangs under `--threads=1,1`, and under `-t 1` the caller never gets
  its thread back. Both happen on `913f2a93` too (`probes/exit_where.jl`).
- After an interrupt, `init!` with `t0 = 0` was once refused as
  `ArgumentInvalid` by `_check_origin`. It was seen once in about 1000
  interrupts and not reproduced.

That refusal and the lost mapping above shared a bullet of `pending.md`, retired
on 2026-12-16 as not worth pursuing. Both come before the door's first write, so
they leave the simulation as it was. A further hunt for the refusal found nothing.
Its processes hung in Julia's safepoint code, or crashed in its collector, and a
plain Julia loop under the same signals hung there too.

The same look found two more places an interrupt can spoil. The first is closed
by D-536, for the better order it gives a roster change. The second is left
alone. Nobody reaches for Ctrl-C on a call this short, and its delivery changes
on Julia 1.15.

- An interrupt inside `attach!` or `detach!`, between the roster's change and the
  end of `reclaim!`, left the claims disagreeing with the roster until the next
  roster change. Of 21 real interrupts timed to land in `attach!`, 12 did so.
- Three bare `catch` blocks take an interrupt for a failed conversion or lookup,
  in `_normalize` (`src/dataplane.jl`), in the compilation of a replayed record
  (`src/trace.jl`) and in `_constant` (`src/descriptor.jl`). The first was
  probed, the other two were read.
