# Staging's garbage: the increment's notes

Step 5 of `../roadmap_publication_garbage.md`. The prototype is meant to be
the implementation, so this file is the increment's record and there is no
brief. It holds the rulings, what the spec and the log do not carry, and,
once the prototype reports, what was built and measured.

## State, 2026-12-21

Stage reached: prototyped, and the readings round ruled. The paced rows are
not run. No spec passage and no log entry is written yet. They land as a
docs commit before the code.

- The user ruled the cell's shape, the budget, who may wait, a call with a
  finding, the harness writer and the spec's home on 2026-12-21. They are
  "The rulings" below.
- The first prototyper built the increment and reported on 2026-12-21. The
  user ratified its readings the same day, under "Rulings of the readings
  round".
- A successor prototyper continued in the same worktree. It rebased onto
  master's `6169982b`, added two tests, answered the question on the masked
  wait and took the figures still owed. On that tree the gate passed with
  13 798 assertions in 37 files and the examples with 344.
- The user ruled on the successor's readings the same day, under "Rulings on
  the successor's readings". The successor is making the one revision they
  ask for, and then runs the gate again and the paced rows.
- The sessions `writer-drain` and `generated` have ended. Master moved past
  `6169982b` in `src/build.jl`, `test/test_build.jl`, `test/fixtures.jl` and
  `design/` alone.
- The drain's compile increment (`../20261221_drain_compile/`) closed on
  2026-12-21, and its final code is `ec118d9d` with one more assertion in
  `c9f3e10a`. The prototype was built on that increment's first patch.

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

## Open

- **Whether lateness gates.** It waits for the paced rows. Step 4 reported
  lateness and did not gate it.
- **The precompile workload's figures**, on which ruling 5 of the
  successor's round depends.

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

Proposed by the coordinator, and the tolerances wait for the paced rows.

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

- The worktree is `../Redstone.jl-worktrees/staging_garbage/wt`, with the
  root `Manifest.toml` copied in. The first prototyper worked at `3affcfbb`,
  a scratch commit of the drain's compile's first patch on `00dfae79`. The
  successor moves it to master's `6169982b`.
- Beside it, under `../Redstone.jl-worktrees/staging_garbage/`:
  `notes_prototype.md`, the prototypers' notes; `report_phase_a.md`, the
  first prototyper's report; and `probes/`, with the probes, their outputs,
  the mutant driver and the paced harness. What the record rests on is
  committed to this folder before the scratch is cleared.
