# Roadmap: publication's garbage

The analysis `pending.md`'s bullet called for is done (§9.8, §10.7, §11.2,
D-269): `../reports/20261211_publication_garbage/report.md`, at `327a54d9`.
This file holds the plan that follows from it, where each step's rulings
live, and what stays open. The findings and the figures live in the reports.
A step's rulings live in its increment's folder. They stood here until
2026-12-20, when this file was pruned.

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

Each step is a set of rulings and then an increment, with the docs landed
ahead of the code.

| step | state | entries | rulings and record |
|---|---|---|---|
| ahead of step 1: `CellStore` removed, `Snapshot` without a scalar parameter, the signal table's names | landed on 2026-12-13 | none | `20261214_run_log/rulings_run_log.md`, "Ahead of step 1" |
| a signal is a bits type | landed | D-518 to D-521 | `../reports/20261214_bits_only_signals/report.md` |
| a run fixes its roster | landed on 2026-12-15 | D-522 | `20261215_fixed_roster/notes_fixed_roster.md` |
| 1. B, the log | landed on 2026-12-16 | D-528 to D-531 | `20261214_run_log/rulings_run_log.md`, `20261214_run_log/notes_run_log.md` |
| ahead of step 2: the table's type as a parameter | landed on 2026-12-18 | D-537 | `20261218_table_type/rulings_table_type.md`, `20261218_table_type/notes_table_type.md` |
| 2. C, publication | pushed on 2026-12-19 | D-539 to D-541 | `20261217_pooled_snapshots/rulings_pooled_snapshots.md`, `20261217_pooled_snapshots/notes_pooled_snapshots.md` |
| 3. no scheduled collection, and no switch on the collector | landed on 2026-12-19 | D-542 | the entry |
| 4. the trace's kept records | pushed on 2026-12-21 | D-543 | `20261220_trace_storage/notes_trace_storage.md` |
| 5. staging's garbage | pushed on 2026-12-21 | D-545 | `20261221_staging_garbage/notes_staging_garbage.md` |

- Steps 4 and 5 are the two the user added on 2026-12-20, the trace first.
- An older record that cites a decision of step 1 by its number, or a
  section of this file by its name, means the step's rulings file above.
- The audit of the signal machinery that steps 1 and 2 drew on is
  `../reports/20261212_signal_machinery/report.md`.

## Lateness, read on 2026-12-19

Step 2's matrix was run again on a quiet machine, the base at `a9d566fd`
against the tip, and a second matrix followed it the same day. The record is
`../reports/20261219_lateness_quiet/report.md`.

- With quiet devices the tip meets the 200 µs tolerance. No frame of nine
  runs started more than 63 µs late, and none overran.
- No run of either tree had a frame more than 405 µs late. The stalls of
  several milliseconds in step 2's first matrix followed the machine.
- With the churn device the tip overruns 1 to 5 times where the base overruns
  94 to 157, and its worst frame is 300 to 405 µs late, about 100 µs later
  than the base's. On both trees every collection starts just after the
  frame's work. The tip's longest pauses are longer, 0.5 to 0.65 ms against
  0.35 to 0.5 ms, for a cause not found.
- **Staging breaks deadlines.** A device that stages four inputs at every
  frame makes the framework allocate 2.1 kB a frame. A collection follows
  about every 13 s and takes 3.8 to 6.8 ms. In 60 s at 80% load 41 to 115
  frames started more than 200 µs late. Steps 4 and 5 cured it (D-543,
  D-545).
- D-542's rejection of a young collection in the pacer's wait rests on the
  tree before steps 1 and 2. The report's section 5.5 says what a schedule
  could still do on the tip, which nobody measured.

## Open after both

The user ruled the order on 2026-12-22. Items 1 to 3 are the first three
bullets of `../pending.md`. The probes of that day are in
`../reports/20261222_publication_open_entries/`.

### 1. The loop's remaining allocations

A read of zero allocated bytes pins each of the three. None needs a paced run.

- **The unbounded log's index list.** Found on 2026-12-20, beside the
  trace's step. Under `log_max = Inf` `order` is a plain vector, and `_place!`
  grows it by `push!` at each retained boundary. After 4000 frames it held
  4000 entries and its buffer had moved. The probe is
  `20261220_trace_storage/probes/order_inf.jl`, its output beside it.
  - A plain vector grown to 3.6 million entries, an hour at 1 kHz, stalled up
    to 2.7 to 13 ms in one `push!`, in three rough repeats
    (`step_and_growth.out`).
  - The candidate cure is to keep no list under `Inf`. Nothing is thinned
    there, and `free` never holds more than the one slot the next boundary
    takes back. The list then reads `2:(live + 1)`, as it did in 16 runs at
    four values of `log_every` (`order_consecutive.out`). It replaces the
    earlier candidate, the index kept in each page's mapped storage.
- **`step!(sim)` allocates at each call.** Found on 2026-12-21, beside
  staging's step, at 336 B. `run!`'s loop does not pay it. A script that
  paces itself, one `step!` a frame, pays it at every frame.
  - On a small model with no stop requester it reads 160 B, with `frames`
    given or not. They are five empty vectors of 32 B, four in the two methods
    of `_ignored_requests` and the call's roster (`step_sites.out`).
  - The 336 B was not reproduced. A model with stop requesters may explain
    it, which was not checked.
- **Replay boxes the frame number.** Found on 2026-12-21, in the same place.
  `_replay_drain!` calls `_discard_staged!` through abstractly typed values,
  so a frame number past 511 is boxed. That is 16 B for each writer at each
  replayed frame. Its pauses in a paced replay were not measured. The finding
  is in `20261221_staging_garbage/notes_staging_garbage.md`, "Found beside the
  increment". A candidate cure passes the `Run`, already on the heap, in place
  of the number.

### 2. The loop's waits on `control.wake`

Found on 2026-12-17. The loop takes this lock at every publication, and §12.3
says that waiters never block the publication and that the loop never waits on
anyone. A device that holds the lock for an instant does delay it.

- **`_status!` takes the lock once a device at every publication**, to read
  `run_tasks`. In `src/` that list is written, read and emptied by the loop's
  task alone, read on 2026-12-22, so the lock there can go.
- **`publish!` takes it to count and notify.** A contended `lock` yields, and
  the loop's thread may then run another task. In
  `20261217_pooled_snapshots/probes/duel.jl` the lock's column waited 25 ms
  beside twelve tasks that compute 10 ms at a time. A retry of `trylock`
  around `GC.safepoint()` does not yield, and waited 1.1 ms. It is safe while
  no holder yields with the lock held.
  - In that probe the takes of a snapshot held the lock too, which they no
    longer do (D-540). The gain on the tip is not measured.

### 3. The campaign on macOS

It runs after items 1 and 2, on the final code, and reads their lateness
again. Each sub-item is a question it answers. A cure that follows from one is
an item of its own.

- **Waking the devices.** Found on 2026-12-17, and no ruling. On a busy
  machine the loop loses more frames when it wakes its devices than when
  they look for themselves. A standalone loop at 1 kHz with two waiting
  devices and one polling ran three times at each load, on 10 cores under
  macOS. The figures are frames with a stall over 100 µs, of 10 000.

  | how a device learns of a boundary | idle | 6 busy processes | 20 busy processes |
  |---|---|---|---|
  | lock and `notify`, as today | 0 to 1 | 834 to 1095 | 1905 to 2736 |
  | the same, the loop never waiting for the lock | 0 to 3 | 657 to 1087 | 1958 to 3446 |
  | a count the devices read on a 1 ms sleep | 0 to 40 | 78 to 143 | 1678 to 2442 |

  With 6 busy processes the lock's wait had 1 to 4 of them and `notify` 26
  to 50. The rest fell in the loop's own code. The cause was not found. A
  check every 1 ms delays a rate-matched output by as much. The probe is
  `20261217_pooled_snapshots/probes/wake_stalls.jl`, its output beside it.
  - The campaign measures the three ways with Redstone itself. The condition
    that Linux is measured too before anything changes stands, and the user
    has no Linux machine. Whether it stays is ruled on the macOS figures.
- **A stall beside a device that stages in a hot loop.** Found on
  2026-12-21, in step 5's paced rows. A device that staged about 6.5 million
  times a second beside a loop at 1 kHz brought one stall of about 1 ms in 4
  runs of 8 with the probe's counting drain, and one frame 219 µs late in 5
  runs without it. A drain that spins on busy and the cell under Julia's
  lock held none in 8 runs each. The user ruled that it does not hold the
  step. The figures and the ruling are in
  `20261221_staging_garbage/notes_staging_garbage.md`, "The paced rows" and
  "Rulings at the landing".
  - The review ran ten repeats of each, interleaved, the same day. A frame
    started more than 200 µs late in 4 runs on the cell without the counter,
    two of them over 1 ms, and in 2 runs on the spinning drain, both over
    1 ms. So the stall is neither the counter's alone nor the try's, and the
    user ruled that it does not hold the push. The rows are in section 4 of
    `20261221_staging_garbage/reports/report_cold_review.md`.
  - Not separated: a hot stager from the machine that day, and what lengthens
    the one frame. The campaign runs the missing row, the loop without the
    stager. The entry closes if that row stalls too.
- **A scheduled collection on the tip.** The last of the three, and the one
  to drop first. D-542 rejects a young collection in the pacer's wait on
  measurements of the tree before steps 1 and 2. On the tip a device's
  collections already start at the head of the wait, so a schedule has no
  pause to move. It could still shorten the pauses by collecting more often,
  and the tip's pauses beside an allocating device are longer than the
  base's, for a cause not found. Neither was measured
  (`../reports/20261219_lateness_quiet/report.md`, sections 5.2 and 5.5).

### Not scheduled

- **Diagnostic records** and **the figures on Linux** are bullets of
  `../pending.md`, under "Unordered".
- **Device-side garbage** is closed. The framework's share ended with D-537
  and D-545, and `pending`, which allocated on every read, is withdrawn
  (D-546). What a device allocates in its own work is its author's, and the
  user guide's bullet in `../pending.md` owes the note.
- **A process split of the loop** stays a paper idea, beside D-400. A
  collection stops every thread of its process, so a split would keep a
  device's garbage, its stretches without a safepoint and its crashes away
  from the loop. The cheaper step moves the one offending device out behind a
  thin device that copies the snapshot's bits. The split is worth reopening
  if a real run shows that the thin device still breaks deadlines.
