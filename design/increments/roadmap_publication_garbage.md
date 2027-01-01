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
  tree before steps 1 and 2. The campaign of 2026-12-22 measured a schedule on
  the current one, and the rejection stands (item 3 below).

## Open after both

The user ruled the order on 2026-12-22, and all three items closed that day. The
probes behind the order are in `../reports/20261222_publication_open_entries/`.

### 1. The loop's remaining allocations, landed

Three loose fixes landed on 2026-12-22, each pinned by a test.

- **The unbounded log keeps no index list.** Under `log_max = Inf` nothing is
  thinned, so the retained slots after the first are `2:(live + 1)`. The list
  it replaces grew by `push!` in the loop. A plain vector grown as far as an
  hour at 1 kHz takes it stalled up to 2.7 to 13 ms in one `push!`, in three
  rough repeats.
- **A one-frame `step!` allocates nothing.** It read 160 B on a small model,
  336 B with a device, whose roster it copied, and 240 B with a stop
  requester. The ignore mask went with it (D-547).
- **A replayed frame allocates nothing.** Two discards boxed a frame number
  past 511, 16 B for each writer, at each frame top and at each advance's end.

### 2. The loop's waits on `control.wake`, landed

Found on 2026-12-17. The loop took this lock at two sites in every
publication, while the design document said that it never waits on anyone.

- **The task registry is read without the lock.** Only the loop's task touches
  it, so the lock protected nothing. It cost one acquisition a device.
- **The count and the notify keep Julia's `lock`** (D-548), and the design
  document now says that the loop may wait there. The counts behind the ruling
  are in `../reports/20261222_wake_lock/`. The 25 ms once recorded here was read
  on a design whose takes of a snapshot held the lock too.

### 3. The campaign on macOS, closed

It ran on 2026-12-22 on the code after items 1 and 2:
`../reports/20261222_lateness_campaign/report.md`. The user closed its three
questions on the figures, and none changes the framework.

- **Waking the devices: today's wake stays.** It costs nothing on a quiet
  machine. Beside 6 busy processes it cost 190 late frames in 50 000 where
  devices that poll cost none, but on a 1 ms sleep a device sees half of the
  boundaries. Beside 20 no way helped. Nothing changes, so the condition that
  Linux is measured first has nothing left to hold.
- **The stall beside a hot stager: closed.** It came in 1 run of 10 with the
  stager and in none of 10 without. The condition set here, that the row without
  the stager stalls too, was not met. The user closed it all the same, since the
  stall was macOS moving the loop to a slow core for a few frames, and stalls of
  up to 0.9 ms came in other rows with no stager.
- **A scheduled collection: D-542 stands.** At 80% load it had 99 late frames in
  200 000 against 79 without it.
- **Found beside them:** a paced run called through `Threads.@spawn` loses far
  more frames beside busy processes than one called from the root task. It is a
  bullet of `../pending.md`.

### Not scheduled

- **Diagnostic records** and **the figures on Linux** are bullets of
  `../pending.md`, under "Unordered".
- **Device-side garbage** is closed. The framework's share ended with D-537
  and D-545, and `pending`, which allocated on every read, is withdrawn
  (D-546). What a device allocates in its own work is its author's, and the
  note that the user guide owes is an item of `roadmap_user_guide.md`.
- **A process split of the loop** stays a paper idea, beside D-400. A
  collection stops every thread of its process, so a split would keep a
  device's garbage, its stretches without a safepoint and its crashes away
  from the loop. The cheaper step moves the one offending device out behind a
  thin device that copies the snapshot's bits. The split is worth reopening
  if a real run shows that the thin device still breaks deadlines.
