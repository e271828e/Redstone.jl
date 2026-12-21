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
| 5. staging's garbage | the design landed on 2026-12-21, and the code is committed and under review, not pushed | D-545 | `20261221_staging_garbage/notes_staging_garbage.md` |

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
  frames started more than 200 µs late. It is the first entry of "Open after
  both" below.
- D-542's rejection of a young collection in the pacer's wait rests on the
  tree before steps 1 and 2. The report's section 5.5 says what a schedule
  could still do on the tip, which nobody measured.

## Open after both

- **Staging's garbage, and the trace's kept records.** Measured on
  2026-12-19, in sections 5.1 and 5.6 of
  `../reports/20261219_lateness_quiet/report.md`: 2.1 kB and 48 objects a
  staged frame for four inputs, and collections of 3.8 to 6.8 ms. The user
  made them this item's next two steps on 2026-12-20, staging first, and
  put the trace ahead later that day. The trace's step was pushed on
  2026-12-21, and its record is
  `20261220_trace_storage/notes_trace_storage.md`. `../pending.md`'s bullet
  holds staging's state.
  - Found on 2026-12-21, beside the drain's compile: the first `stage!` on
    a writer type compiles on the caller's task, outside the frame. The call
    takes 83 to 89 ms for a harness writer of 4 faces and 507 to 535 ms for
    one of 300. Not measured: how the time splits between `_normalize`,
    which specializes per writer type and builds the batch through a splat,
    and the rest of the call. The probe is
    `20261221_drain_compile/probes/first_drain.jl`, and the figure is "stage
    or replay!" on the live rows of its output beside it.
- **The unbounded log's index list.** Found on 2026-12-20, beside the
  trace's step. Under `log_max = Inf` `_reserve!` returns before it maps the
  index lists, since no page exists yet. `order` then stays a plain vector,
  and `_place!` grows it by `push!` at each retained boundary. After 4000
  frames it held 4000 entries and its buffer had moved. Under a bound of
  1000 it stayed the door's mapped list. The probe is
  `20261220_trace_storage/probes/order_inf.jl`, its output beside it.
  - Not measured: the stall when the buffer grows, which may copy the whole
    list inside the loop. After an hour at 1 kHz with every boundary
    retained the list is 29 MB.
  - A candidate cure is the index kept in each page's mapped storage.
  - It is low priority. `log_max = Inf` is the explicit opt-out, and a
    finite bound maps both lists at the door.
  - The comment on `_claim_slot!` called a page the one allocation the log
    makes in the loop. It is corrected.
- **Device-side garbage.** What remains once B and C land. The framework's
  share was staging's rebuild of every batch and the boxing of a device's
  gather. The boxing ended with D-537, and a device that waits and gathers
  allocates nothing (`20261217_pooled_snapshots/notes_pooled_snapshots.md`,
  section 4). Staging is its own item, above. The larger share is a device's
  own work, which a guide note for device authors addresses, and for a
  bridge an encoding in another process.
  - **`pending` allocates on every read.** Found on 2026-12-21, beside
    staging's step, and the user ruled it no budget there. The type of the
    value it returns is known only at run time, so the read boxes it. A
    device that staged in a hot loop and read four slots a pass brought 150
    collections in 200 000 unpaced frames, where the same device without
    the reads brought none. A GUI that peeks every widget at each render is
    the case that would pay. What one read allocates, before the step and
    after it, is measured for the step's record,
    `20261221_staging_garbage/notes_staging_garbage.md`. The user ruled
    on 2026-12-21 that `pending` is removed before the release, under "Exact
    types at staging" in `../pending.md`.
- **A scheduled collection on the tip.** D-542 rejects a young collection in
  the pacer's wait on measurements of the tree before steps 1 and 2. On the
  tip a device's collections already start at the head of the wait, so a
  schedule has no pause to move. It could still shorten the pauses by
  collecting more often, and the tip's pauses beside an allocating device are
  longer than the base's, for a cause not found. Neither was measured
  (`../reports/20261219_lateness_quiet/report.md`, sections 5.2 and 5.5).
- **Diagnostic records.** A report copies its writer's ring, so a
  diagnostic reported every frame allocates a record a frame, as a run held
  at the step floor does through `StepFloor`. Neither prototype changes it.
  The finding is in item 3 of `roadmap_test_suite.md`.
- **Replay boxes the frame number.** Found on 2026-12-21, beside staging's
  step. `_replay_drain!` calls `_discard_staged!` through abstractly typed
  values, so a frame number past 511 is boxed. That is 16 B for each writer
  at each replayed frame, so a replay makes garbage at every frame from the
  512th on. Its pauses in a paced replay were not measured. The finding is
  in `20261221_staging_garbage/notes_staging_garbage.md`, "Found beside the
  increment".
- **`step!(sim)` allocates 336 B at each call**, through its keywords.
  Found on 2026-12-21, in the same place. `run!`'s loop does not pay it. A
  script that paces itself, one `step!` a frame, pays it at every frame.
  Where in the call the bytes come from was not looked for.
- **A stall beside a device that stages in a hot loop.** Found on
  2026-12-21, in step 5's paced rows. A device that staged about 6.5 million
  times a second beside a loop at 1 kHz brought one stall of about 1 ms in 4
  runs of 8 with the probe's counting drain, and one frame 219 µs late in 5
  runs without it. A drain that spins on busy and the cell under Julia's
  lock held none in 8 runs each. The rows do not separate the counting
  drain, which does not ship, from the cell. The user ruled that it does not
  hold the step and that the step's cold review runs the deciding probe. The
  figures and the ruling are in
  `20261221_staging_garbage/notes_staging_garbage.md`, "The paced rows" and
  "Rulings at the landing".
  - The review ran ten repeats of each, interleaved, the same day. A frame
    started more than 200 µs late in 4 runs on the cell without the counter,
    two of them over 1 ms, and in 2 runs on the spinning drain, both over
    1 ms. So the stall is neither the counter's alone nor the try's, and the
    user ruled that it does not hold the push. The rows are in section 4 of
    `20261221_staging_garbage/reports/report_cold_review.md`.
  - Not separated: a hot stager from the machine that day, since no row ran
    without the stager, and what lengthens the one frame. The spinning drain
    read 0 of 8 for the prototypers and 2 of 10 for the review.
- **Linux.** Nothing was measured there. The baseline and the combined tree
  are measured again on a Linux host before the release notes claim a
  figure.
- **A process split of the loop** stays a paper idea, beside D-400.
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
  check every 1 ms delays a rate-matched output by as much. It is measured
  with Redstone itself, and on Linux, before anything changes. The probe is
  `20261217_pooled_snapshots/probes/wake_stalls.jl`, its output beside it.
- **The loop's own waits on `control.wake`.** Found on 2026-12-17, and no
  ruling. Under the slots this lock remains, at every publication.
  - A contended `lock` yields, and the loop's thread may then run another
    task. In `duel.jl` the lock's column waited 25 ms beside twelve tasks
    that compute 10 ms at a time. A retry of `trylock` around
    `GC.safepoint()` does not yield, and waited 1.1 ms. It is safe while no
    holder yields with the lock held.
  - `_status` takes the lock once a device at every publication, to read
    `run_tasks`. That list looks written, read and emptied by the loop's
    task alone. This is not confirmed.
  - §12.3 says that waiters never block the publication and that the loop
    never waits on anyone. A device that holds the lock for an instant does
    delay it.
