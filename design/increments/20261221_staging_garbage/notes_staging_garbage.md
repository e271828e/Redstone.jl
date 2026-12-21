# Staging's garbage: the increment's notes

Step 5 of `../roadmap_publication_garbage.md`. The prototype is meant to be
the implementation, so this file is the increment's record and there is no
brief. It holds the rulings, what the spec and the log do not carry, and,
once the prototype reports, what was built and measured.

## State, 2026-12-21

Stage reached: closed and pushed. The design is D-545, and the code is
`e2185ca0`, reviewed cold and fixed as `79764489`, with the reviewer's check
of the delta. The user ruled on the landing and on the review, diffed the arc
and asked for the push, all on 2026-12-21. The gate passed on the pushed
code, with 13 813 assertions in 37 files, and the examples with 344. The
sub-bullet is retired from `../../pending.md`, and the scratch is cleared.

| what | commit |
|---|---|
| the first rulings, and the probe of a batch held in the cell | `8bf5864f` |
| the readings round, the four issues found beside, `pending` on the roadmap | `bc3db577` |
| replay's boxed frame and `step!`'s 336 B on the roadmap | `d2f1f4c0` |
| the replayed writer's unused cell on the persistence bullet | `502723ed` |
| the rulings on the successor's readings | `85825db3` |
| D-545 and its spec passages | `fc2cc5b5` |
| this record | `7dee2da6` |
| the rulings at the landing | `b6857369` |
| the code, `patches/prototype.patch` as it stood | `e2185ca0` |
| the cold review's report | `6457b60b` |
| the rulings on the review, with F4's wording in the spec and D-545 | `9ffee97a` |
| the review's fixes | `79764489` |
| the delta check's record, with the review's and the fixer's probes | `7b144e23` |

- All are pushed, through `7b144e23`. That push also carried `9b86c5f2`,
  another session's fix to `src/build.jl`, and `eaf4865d`, `d2f4fb5c` and
  `99091da0`, the rulings of exact types at staging.
- On `e2185ca0`'s tree, before its commit, the gate passed with 13 803
  assertions in 37 files and the examples with 344, under Julia 1.13.5 at
  `-t auto`. It was the first full gate over `9b86c5f2`.
- The final tree is the worktree's `6169982b` with `patches/prototype.patch`,
  11 files, 501 lines added and 85 removed. On it the gate passed with 13 803
  assertions in 37 files and the examples with 344. The patch applies to
  `fc2cc5b5`, checked with `git apply --check`.
- Master's `9b86c5f2`, a fix to `src/build.jl` by another session, had
  passed its routed subset alone.
- The inspector's source and tests name none of `DeviceHandle`'s parameters,
  `pending`, `stage!` or `StagingCell`. No pin bump is owed.
- Two prototypers built this. The first stopped at its context limit, and
  the second rebased, revised and ran the paced rows. Their four reports and
  their notes are in `reports/`.

## Where the item stood

- A staged frame of four inputs allocates 1504 B: 256 B and 6 objects at
  `stage!`'s own call, 1184 B and 27 objects in `_normalize`, and 64 B and 1
  object for the boxed batch
  (`../../reports/20261219_lateness_quiet/report.md`, section 5.6). The
  trace's 611 B ended with D-543.
- On the staging device of `rt2.jl` at 80% load for 60 s, the tip after
  D-543 has 4 to 5 collections, 2.4 to 2.8 ms of pause in all and 8 to 19
  frames more than 200 µs late
  (`../20261220_trace_storage/notes_trace_storage.md`, "The accepting
  figures").

## The rulings

The user's, on 2026-12-21, each on the coordinator's recommendation.

1. **A clean `stage!` through a device's handle allocates nothing.** The
   budget is zero and not one object.
   - A young collection pauses about as long as the 200 µs tolerance
     whatever is pending, so a run has to make no garbage
     (`../roadmap_publication_garbage.md`, "What the analysis found").
   - With the box alone left, four inputs at 1 kHz make 64 kB/s. By the
     coordinator's arithmetic on the report's 26 to 32 MB between
     collections, a collection would follow about every five minutes. This
     was not measured.
   - The box is as wide as the claim. For a writer of 300 `Float64` faces a
     batch is 2704 B, whatever a stage touched.
   - The coordinator took the number as ruled with the shape of ruling 2,
     and the user did not object.
2. **The staging cell holds its batch itself, under a word of three states
   that the loop only tries.** The states are empty, pending and busy. A
   stager waits out busy, takes it, merges its batch into the cell's in
   place and leaves pending. The drain tries pending to busy. When it fails
   it skips that writer. When it succeeds it copies the batch, leaves empty,
   and records and applies the copy.
   - The handoff by reference (§11.1's first rule, D-022) is what the box
     existed for. Every signal is a bits type since D-518, so a whole batch
     is bits and can live in the cell.
   - **A drain that meets a stage in flight leaves that writer's whole
     pending set to the next frame.** No write is lost. A device that stages
     in a hot loop can delay its own inputs and no other writer's, and §11.1
     already accepts late staging from a device.
   - *Rejected, the fresh box of today:* it is the garbage of ruling 1.
   - *Rejected, three boxes per writer that the stager reuses, each with a
     flag the drain sets when done:* neither side waits, but it needs one
     stager at a time, a release at every taker of the cell, and the most
     code.
   - *Rejected, the batch as an `@atomic` field under Julia's own lock:* it
     is the least code, and it allocates nothing
     (`probes/inline_cell.jl`, its output beside it). The lock is a spin
     lock, so the drain would spin for as long as the system keeps a
     device's thread off its core inside a copy. It stays the baseline the
     prototype measures against.
   - *Not reopened, a cell per face (D-024):* it would drop the merge, but
     it loses a batch applied whole, and a value wider than a word needs the
     same guard.
3. **Any task may stage through one handle.** The merge runs under the
   word, so several stagers are safe, and the docstring's "from any task at
   any moment" stands. §11.4's sentence on a single writer and the harness
   cell's exception (D-200) fold into one statement for every cell.
4. **Only the loop inside a frame tries, and everything else waits.**
   - A stager, a `pending` read and a door wait out busy. Each waits for one
     copy at most. A door must wait, since §12.6 promises that it leaves the
     cells empty.
   - `pending` takes the word, or it would read a batch half written. A
     read can therefore make a drain skip. The prototype counts how often.
   - Replay's discard tries as the drain does. A batch it misses is
     discarded at the next frame top, under that frame's number.
5. **A call with a finding is outside the budget**, as a noisy boundary is
   in §9.8. The diagnostic and the ring's copy are allocated. A device that
   stages a bad face at every poll makes garbage at every poll.
6. **The harness writer takes the same shim and no budget.** `reclaim!`
   replaces it at every roster change, so the simulation's type cannot
   carry its type. Its callers are scripts and the REPL. The prototype
   reports what `stage!(sim, …)` allocates.
7. **The rule is a fifth budget in §9.8, and the mechanism goes in §11.4.**
   Three passages change beside them: §11.1's first rule, which no longer
   covers staging, §11.4's sentence on the CAS merge and its bounded retry,
   and §11.4's "one `atomicswap`" for the drain. One log entry amends
   D-022, D-024, D-200 and D-202.
8. **What stays as it is.** The batch as a values tuple and a mask (D-202),
   which is what lets the cell hold it. One cell per writer with the merge,
   newest wins per face (D-104). Every diagnostic site at staging (D-044).
   `"face" => value` pairs as the only way in. A `NamedTuple` entry would
   make the shim static, but it would be a second entry or put the face
   names in the writer's type, and names that arrive at run time are the
   case §11.4 designed for.

## Rulings of the readings round, 2026-12-21

The user's, on the first prototyper's readings and the coordinator's
recommendations. The figures are the prototyper's, from the probes named in
"Scratch", and they join the record with the final tree's.

1. **A value that converts is outside the budget.** An `Int` staged to a
   `Float64` face takes the path of a call with a finding. It costs 496 B
   and 796 ns, against 76 to 79 ns for a value of its declared type. Its
   `convert` runs before the stager takes the word.
   - *Rejected, a typed path for it:* it needs the face's declared type at
     compile time, so the handle's type would carry the writer's, which
     ruling 2 rejects.
2. **The handle's type stays, and the shim takes the writer unspecialized.**
   - The 256 B at `stage!`'s own call came from its unspecialized `Vararg`,
     which boxed the pairs into a dynamic call. `Vararg{Pair,N}` and a
     static call into the shim end it.
   - The shim compiles per call shape and never per writer. The first
     `stage!` on a writer of 300 faces takes 133 to 152 ms, where it took
     507 to 535 ms, and it no longer grows with the writer's width.
   - The shim does not know the cell's type. It reads and writes the word
     and the batch through the cell's address, and it stores each value at
     an offset read off the cell's runtime type, as the trace's record is
     written since D-543. The cold review probes this code.
   - *Rejected, the handle's type carrying the writer's, D-537's move:* a
     device's `loop` with its primitives compiles in 182.6 ms for the first
     handle type and 17.9 ms for each further one, the shim would compile
     per writer type, and every handle primitive would change.
   - *Rejected, the offsets kept in the `Writer`:* a second home for the
     batch's layout. *Rejected, a generated switch over positions:* its
     compile grows with the width.
3. **A waiter yields and retries, and the busy span is masked against
   interrupts.**
   - A pure spin deadlocks when the holder is a task on the waiter's own
     thread.
   - An interrupt between the take and the leave would leave the cell busy
     for good, and every later door would hang. `src/sim.jl` masks spans
     for §12.4 already.
   - `pending` copies the bytes of one slot while it holds the word, and
     builds the value after it leaves.
   - Ratified subject to the successor's answer on whether a waiter can
     yield while masked.
4. **No door compiles a writer's stage path.** A door could compile the
   one-pair shapes alone. That costs 195 to 211 ms on a process's first
   door, and a four-pair call would still compile for 58 to 62 ms at its
   first use. The call's shape is the author's, and no door knows it. A
   paced row reads whether a device's first stage, some frames into a run,
   reaches the loop.
5. **`pending` has no budget.** It allocates on every read, since the type
   of what it returns is known only at run time. The finding is under
   "Device-side garbage" in `../roadmap_publication_garbage.md`.

## Rulings on the successor's readings, 2026-12-21

The user's, on the coordinator's recommendations.

1. **The late discard is a function of its own.** A replaying frame top
   keeps `_discard_staged!(writer, cell, frame)`, which tries. The tail of a
   replaying advance calls `_discard_late_batch!`, which waits. So D-544's
   compile of the discard at the replay door, and the pins on it, stand as
   the drain's compile increment wrote them. The late discard compiles once
   per writer type at the first replaying advance's tail, in 4.4 ms for a
   device's writer and 5.2 ms for the harness writer, after the last frame.
   - *Rejected, one function that takes the try or the wait as an argument:*
     the door's `precompile` would match no method, and the waiting variants
     would be further specializations after the door, which the replay pin
     reads.
2. **The busy span is not masked.** This replaces the mask of ruling 3 of
   the readings round.
   - An ordinary interrupt lands at a safepoint, and a busy span holds none:
     no call, no allocation, no yield. A mask there defers nothing. A forced
     interrupt throws inside a mask and clears it. Both were probed.
   - The pins that read zero allocation watch the span for a safepoint that
     a later edit would add.
   - The successor had kept the mask and shown that a task may yield while
     masked, since the count belongs to the task. With no mask the question
     is closed.
3. **A forced interrupt inside a busy span leaves the cell busy for good,
   and that is accepted.** A later door, every stager and every `pending`
   read of that cell then wait forever, and the drain skips that writer.
   The window is one copy long. Julia warns that a forced interrupt may
   leave state inconsistent. The spec says so, and the span joins the sites
   of the Julia 1.15 interrupt bullet in `../../pending.md`.
4. **`pending` allocates nothing when nothing is pending.** The prototype's
   read made its copy buffer before the take, whatever the cell held: 32 B
   for a `Float64` face and 48 B for an `SVector{3,Float64}` one, where
   master's read allocated nothing. It is the common case for a GUI. The
   read now returns on an empty word or a clear mask bit before it
   allocates, and a pin holds it at zero. A read that finds a value has no
   budget, by ruling 5 of the readings round: 80 B and 128 B for those two
   faces, where master's took 192 B and 224 B.
5. **One `stage!` is tried in the package's precompile workload.** A
   process's first `stage!` costs 139 to 189 ms at 4 faces and at 300, read
   under load, where it cost 83 to 89 ms and 507 to 535 ms. Nearly all of it
   is the shim's one compile, which does not depend on the writer. After it
   a first `stage!` takes 6 to 8 ms, and a new call shape 34 to 55 ms. The
   successor measures whether the package's cache keeps that compile.

## Rulings at the landing, 2026-12-21

The user's, on the recommendations of both coordinators.

1. **The stall beside a hot-loop stager does not hold the increment.** The
   cold review runs the probe that decides it, and the finding is on the
   roadmap's "Open after both". The figures are under "The paced rows".
   - The stall clusters on the probe's counting drain, which does not ship.
     Without the counter one frame of 300 000 started 219 µs late.
   - The review comes before the push, so the user rules on its probe before
     the code leaves the machine.
   - A probe that blames the cell reopens ruling 2 and D-545. A drain that
     spins on busy has the hazard that ruling rejected Julia's lock for.
2. **The staging device's row gates on lateness, and the hot-loop row is
   reported.** The third accepting figure is met. The fourth is a count of
   skips and sets no threshold.

## Rulings on the review, 2026-12-21

The user's, on the coordinator's recommendations. The findings are F1 to F10
of `reports/report_cold_review.md`. Between the review and these rulings the
user ruled the next increment, exact types at staging
(`../20261221_exact_staging/notes_exact_staging.md`), which removes `convert`
from staging and removes `pending`. Four of the six are read with it in view.

1. **The stall does not hold the push.** The review's ten repeats of each row
   held a frame more than 200 µs late in 4 runs on the cell without the
   counter and in 2 on the spinning drain. The stall is therefore neither the
   counting drain's alone nor the try's, and nothing reopens ruling 2 or
   D-545. The control the review lacked, ten repeats of the quiet staging
   device, was first set for the delta check and then dropped. Nothing in the
   push depends on it, and it compares only against rows of its own day, so
   whoever takes the stall from the roadmap runs every row together.
2. **A busy span holds "no call into Julia code" (F4).** The compiled spans
   call the C library's copy routines, which hold no safepoint. The wording
   changes in §11.1, §11.4, D-545 and the comment on `_try_pending!`, and the
   code stands. D-545 was not pushed, so it is corrected in place.
3. **The budget past 32 pairs goes to exact types at staging (F5).** That
   item rewrites the fifth budget and both docstrings and extends the budget
   to the harness writer, so the choice between a bound and a tuple entry is
   made once, there. Until then §9.8 and the docstring of `stage!` state no
   bound. The finding is under that item's "Open" and on its bullet of
   `../../pending.md`.
4. **`pending` with a slot outside the claim takes nothing (F9).** The read
   now throws `BoundsError` whatever the cell holds, where master returned
   `nothing` on an empty cell. No docstring sentence and no pin record it,
   since `pending` is removed before the release.
5. **F1's fix and its pin stay until exact types at staging deletes them.**
   The defect corrupts memory in what this increment pushes, and the fix is
   one type assertion.
6. **The pin that `pending` waits out a busy word stays (F2)**, for as long
   as `pending` does.

The coordinator's own, on the rest:

- F3, F6's workload line, F7, F8 and F10 are fixed as the review asked.
- The two mutants that weaken the word's memory orderings and
  `pending_no_second_check` are accepted survivors, for the review's reasons.
- `no_precompile_stmt` is an accepted survivor. The fixer found no
  deterministic pin, since `--trace-compile` names only the root of a compile
  and the shim is a static callee of the outer `stage!`. Nobody measured what
  the statement saves. Exact types at staging changes the shim and measures a
  first `stage!` again, so the timing is under that item's "Open".

The user's, later that day, on the rest of the review: the delta check is
narrowed to a reading of the delta and the mutants of the pins that outlast
exact types at staging, the door's, the empty stage's and the workload's. The
reviewer runs no gate, since the coordinator ran it on the fixes' tree.

## The review's record

The report is `reports/report_cold_review.md`. The fixes are `79764489`, by a
fixer and, for F4's comment, the coordinator. On that tree the gate passed
with 13 813 assertions in 37 files, ten more than before, and the examples
with 344.

| finding | what was done | the pin's mutant, and where it goes red |
|---|---|---|
| F1, a `convert` that returns another type reaches the raw store | `convert(declared, value)::declared` in `_stage_findings!`, so the case is an `EntryTypeMismatch` or an `:unconvertible` refusal | `f1_no_assert`: four lines of the new testset in `test_dataplane.jl` |
| F2, nothing pins that `pending` waits | a testset by the stager test's pattern | `pending_tries` and `reader_no_take`: the parked check |
| F3, the door test's 0.2 s window | the door parks on the busy word, and the window is gone | `door_tries`: the parked check and the empty cells |
| F4, "no call" | the wording, by ruling 2 | none, a wording |
| F5, the budget past 32 pairs | nothing here, by ruling 3 | none |
| F6, the workload's stage line | a second fresh process stages on the workload's model, and its trace names no `stage` | `no_workload_stage`: the trace shows the harness `stage!` compiling |
| F6, the `precompile` statement | nothing, an accepted survivor | `no_precompile_stmt` survives |
| F7, a stage of no pairs | a testset: the cell stays empty and the trace takes no batch | `empty_stage_merges`: both lines |
| F8, F10 | the comments corrected | none |
| F9, `pending` with a bad slot | nothing, by ruling 4 | none |

- A `Float32` returned by a `convert` to `Float64` was converted again on
  master, silently. It is now a mismatch or a refusal.
- The accepted survivors: `leave_monotonic`, `cas_monotonic`,
  `pending_no_second_check` and `no_precompile_stmt`. The stress probe that
  catches the first two on arm64 is `p5_stress.jl` of the review's probes.
- `design/tools/comment_check.jl` reads two consecutive triple-quoted string
  constants as a docstring, and so reports `test/test_precompile.jl:36`. The
  tool is left as it is.
- **The delta check.** The reviewer read the delta from `e2185ca0` to
  `79764489` against its findings and `../../rules/code_rules.md`, and found
  each fix as asked and nothing beyond the findings. On a scratch copy at
  `79764489` the three mutants of the lasting pins went red: `door_tries` at
  `test_dataplane.jl:710` and `:714`, `empty_stage_merges` at `:626` and
  `:628`, and `no_workload_stage` at `test_precompile.jl:68`. The script and
  its output are `probes/review/mutants_delta.py` and `mutants_delta.out`.
- The reviewer holds that `no_precompile_stmt` can be pinned, by a delta of
  `stage_writes!`'s specializations across a device's first stage in a fresh
  process. It is not built here, and it is under "Open" in the notes of exact
  types at staging, with the statement's timing.
- The review's folder and the fixer's are copied to `probes/review/` and
  `probes/fix/`.

## Open

- **Glosses left as they were.** Other sections gloss the drain as "the
  frame-top swap" and the cell as an "atomic holding place". Both still read
  true loosely, and D-545's docs commit did not sweep them.

## The shape built

Per file, from the prototypers' reports in `reports/`.

- **`src/dataplane.jl`.** `StagingCell{B}` holds `@atomic state::UInt8`, one
  of `CELL_EMPTY`, `CELL_PENDING` and `CELL_BUSY`, and the batch `batch::B`.
  - Every taker reaches the word and the batch through the cell's address:
    `_try_pending!`, one compare-and-swap from pending to busy;
    `_wait_pending!` and `_wait_busy!`, which yield and retry; `_leave!`; and
    `_held_batch`, which copies the batch ahead of the leave.
  - The shim is `stage_writes!`. It takes the writer unspecialized and
    specializes on the pairs' types alone. `_typed_positions` gives each
    pair's position, or 0 for a face off the surface or a value not of its
    face's declared type. With every position found, `_merge_cell!` stores
    each value at its offset, sets the mask bytes and leaves the word
    pending. A stage into an empty cell clears the stale mask first.
  - Any other call goes to `_stage_findings!`, the old `_normalize` with
    every diagnostic site, D-492's refusal of the whole call and D-494's
    order. It converts before the take.
  - `_drain!` tries, and returns `false` on a busy or an empty word.
    `_normalize`, `_merge` and `stage_batch!` are gone.
- **`src/devices.jl`.** `stage!(handle, writes::Vararg{Pair,N}) where {N}`
  calls the shim. `pending` reads through `_copy_slot!`: a first take reads
  the slot's mask byte alone and returns before any allocation, and a set bit
  brings a second take that copies the slot's bytes. The docstrings of
  `stage!` and `pending` say the skip, the budget and the wait.
- **`src/sim.jl`.** A door's `_reset_periphery!` empties each cell through
  `_empty_cell!`, which waits. `stage!(sim, …)` calls the same shim under the
  roster's lock. `_discard_staged!(writer, cell, frame)` tries, and
  `_discard_late_batch!` waits. Both end in `_discard_held!`.
- **`src/precompile.jl`.** The workload stages one pair through the harness
  writer, and one `precompile` statement covers the same shape on a device's
  route.
- **The tests.** `test/utils.jl` gains `staged_batch(writer)`, which every
  former read of `cell.pending` uses. `test/test_dataplane.jl` gains the
  fixture `MixedSink` and the testsets below. `test/test_trace.jl` gains the
  two replay tests.

## The figures

The prototypers', from the probes in `probes/`. Compile figures are from
fresh processes with `--startup-file=no`.

| what | before | now |
|---|---|---|
| `stage!(handle, four pairs)`, into an empty cell or merging | 1504 B | 0 B |
| `stage!(sim, …)`, clean | not measured | 0 B |
| an `Int` staged to a `Float64` face | not measured | 496 B, 796 ns |
| a face off the claim | not measured | 451 B, 15 objects |
| one pair, a writer of 4 faces | not measured | 76 to 79 ns |
| one pair, a writer of 300 faces | not measured | 253 to 256 ns |
| a process's first one-pair `stage!`, 4 faces | 83 to 89 ms | 3.8 to 4.9 ms |
| the same, 300 faces | 507 to 535 ms | 3.8 to 5.4 ms |
| the same without the workload's line | as above | 93 to 111 ms |
| a first four-pair call | with the above | 27 to 36 ms |
| `pending`, nothing pending | 0 B | 0 B |
| `pending`, a `Float64` found | 192 B | 80 B |
| `pending`, an `SVector{3,Float64}` found | 224 B | 128 B |

- The package's precompile and load take 15.3 to 15.6 s with the workload's
  line and without it.
- An empty `drain!` takes 129 to 133 ns, and four pending values add 30 to
  60 ns.
- Unpaced, a device staging in a hot loop made 1.3 % of 200 000 frame tops
  skip, and 1.8 % with four `pending` reads a pass.

### The paced rows

At 1 kHz, the frame's work filling 80 % of the budget, for 60 s, log off, the
display asleep. Each cell is the least, the median and the most of its
repeats. No row had a collection.

| row | repeats | B a frame | worst lateness, µs | frames over 200 µs late | peak debt, µs |
|---|---|---|---|---|---|
| the staging device | 3 | 0 | 64/65/79 | 0/0/0 | 0/0/19 |
| the same before this step, trace on | 3 | 1504 | 1061/1246/1429 | 8/17/19 | not kept |
| a first stage 5 s in | 3 | 125 | 71/71/76 | 0/0/0 | 0/0/0 |
| the same, its call precompiled by the probe | 3 | 15 | 65/66/73 | 0/0/0 | 0/0/0 |
| hot-loop stager, the probe's counting drain | 5 | 0 | 51/51/1069 | 0/0/12 | 0/0/1041 |
| hot-loop stager, no counter | 5 | 0 | 41/62/219 | 0/0/1 | 0/0/192 |
| hot-loop stager, a drain that spins on busy | 5 | 0 | 50/62/81 | 0/0/0 | 0/0/0 |

- The staging device's row before this step had 4 to 5 collections and 2.4
  to 2.8 ms of pause.
- A first stage 5 s into a run compiled for 36 ms on the device's task, and
  for 10 ms with its call precompiled.
- The hot-loop stager staged about 6.5 million times a second, and 6.3 to
  6.9 % of its frame tops skipped.
- **The stall.** With the counting drain 4 runs of 8 held one stall, the
  first three repeats included. Without it 1 run of 5 held one of 219 µs.
  The spinning drain held none in 8. Each stall has one frame that computes
  about 200 µs long, and then one frame that starts about a period late.
  - Excluded: a collection, the stager on the loop's thread, and a skip at
    the stalled frame's top or within two frames of it.
  - Not separated: the counting drain, which the probe installs and which
    does not ship, from the ruled cell.
- A first try of the rerun was stopped, since the display woke two and a half
  minutes in. Its output is not kept.

## What the tests pin

Each with the mutant that turns it red, all run on the final tree through
`probes/mutants.py`, its output `probes/mutants_rev.out`.

- A clean `stage!` allocates nothing: four pairs of mixed types into an
  empty cell (`vararg`, `closure_offsets`), a merge with a `Symbol` key
  (`merge_alloc`), one face of 300 (`wide_alloc`), and `map_input` end to
  end (`map_input_alloc`).
- A `pending` read that finds no value allocates nothing, on an empty cell
  and on a batch without the face (`pending_alloc_first`,
  `pending_bit_ignored`).
- Four stagers through one handle beside a draining task lose no write and
  tear no batch (`drain_ignores_busy`, `stager_no_take`).
- A stage into a drained cell starts a fresh batch (`no_mask_clear`).
- A frame top that meets a stage in flight leaves the whole pending set to
  the next top (`drain_ignores_busy`).
- A stager waits out a stage in flight, yielding, and merges
  (`stager_no_take`, red on 5 runs of 5).
- A door waits out a stage in flight and leaves every cell empty
  (`door_tries`). Its kill rests on a window of 0.2 s.
- A replaying frame top skips a stage in flight, and the next top discards it
  (`replay_ignores_busy`).
- A replaying advance's tail waits out a stage in flight and discards its
  batch (`late_tries`).

The drain's compile increment's pins on `specialization_counts` stand
unchanged.

## Bookkeeping

- D-545, with annotations on D-022, D-024, D-104, D-200, D-202 and D-270.
- `../../pending.md`: the sub-bullet "Staging's garbage", and the busy span
  on the Julia 1.15 interrupt bullet.
- `../roadmap_publication_garbage.md`: step 5's row, and three entries under
  "Open after both".
- The code's commit retires nothing. The sub-bullet goes at the increment's
  close.

## Out of scope

- The four issues under "Found beside the increment".
- What a `pending` read allocates when it finds a value.
- A stage of a value that converts.

## The cold review's charter

- The pointer code: the offsets against Julia's layout, every
  `GC.@preserve`, and the orderings of the word's loads, stores and
  compare-and-swaps.
- That no busy span holds a call, an allocation, a yield or a safepoint, in
  the compiled code.
- The cell under real concurrency, at `-t 1` and at `-t auto`.
- The door test's window of 0.2 s, and whether the pattern of the stager's
  test can replace it.
- The docstrings and the comments against D-545 and its passages.
- The stall beside the hot-loop stager, by ruling 1 at the landing: ten
  repeats each without the counter and on the spinning drain, or a counter
  that writes nothing on the loop's path.
- The gate on the tip, the first over `9b86c5f2`.

## Handover

This session stops at its context limit. A fresh session lands the increment.

- It reads this file, `../../pending.md`'s sub-bullet,
  `../../rules/increment_rules.md` and `../../rules/code_rules.md`, and never
  the old transcript.
- Its steps: the user's two rulings, since made; `git apply
  patches/prototype.patch` on the real tree; the gate and the examples'
  tests, which `src/sim.jl`'s row of the routing table asks for, and the
  commit; the cold review by a fresh high-tier agent, under the charter
  above; the adjudication, the fixer and the reviewer's check of the delta;
  the user's diff; the push; and the scratch cleared.
- The prototypers answer only the session that launched them. A revision
  goes to a fresh agent, from this file and `reports/`.
- The sessions `writer-drain` and `generated` have ended, and no other
  session works on the tree.

## Found beside the increment

By the first prototyper, on 2026-12-21. None is acted on here. The first
and the last are also under "Open after both" in
`../roadmap_publication_garbage.md`, at the user's ruling.

- **`_replay_drain!` boxes the frame number.** It calls `_discard_staged!`
  through abstractly typed values, so a frame past 511 is boxed. That is
  16 B for each writer at each replayed frame, as before this step.
- **A stage of many pairs is quadratic in its face lookups.** Each pair
  finds its position by a linear search of the writer's faces. A call of
  300 pairs on a writer of 300 faces takes 54 µs. A table from face to
  position would end it, and would be a second home for the schema.
- **`_replay_writer` builds a `Writer` whose staging cell nothing uses.**
  It is on the persistence bullet of `../../pending.md`, with the question
  of what a loaded trace is in memory.
- **`step!(sim)` allocates 336 B at each call**, through its keywords.

## The accepting figures

Proposed by the coordinator. All four are met on the final tree, and the
figures are under "The figures". The third gates on lateness and the fourth
is reported, by ruling 2 at the landing.

1. The gate and the examples' tests pass.
2. `allocated_bytes` reads zero on a `stage!` through a handle: four faces
   of mixed types all staged, one face of 300, a stage that merges into a
   pending batch, and the `map_input` idiom end to end. Every drain that
   reads zero today still does.
3. On the staging device of `rt2.jl` at 80% load for 60 s the run has no
   collection, and its lateness reads as the rows with quiet devices.
4. A device that stages in a hot loop beside a paced loop: the count of
   drains that skip, on the ruled cell and on the baseline under Julia's
   lock.

Reported beside them: the time of a stage and of a drain at 4 and at 300
faces, what `stage!(sim, …)` allocates, and the first `stage!`'s compile.

## Scratch

Cleared on 2026-12-21, after the push. It was under
`../Redstone.jl-worktrees/staging_garbage/`, and what it held is listed
below. The review's worktrees and its folder, the fixer's folder and the
coordinator's gate logs went with it. What the record rests on is in this
folder: `patches/`, `probes/`, with `probes/review/` and `probes/fix/`, and
`reports/`.

- `wt`, the worktree, detached at `6169982b` with the increment as its
  uncommitted diff and the root `Manifest.toml` copied in.
- `probes/`, of which this folder's `probes/` and `patches/` hold a copy,
  less the throwaway trees `wt_mut`, `wt_baseline`, `wt_master` and
  `tip_export`.
- `notes_prototype.md` and the four reports, copied to `reports/` here.
