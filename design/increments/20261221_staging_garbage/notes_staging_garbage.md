# Staging's garbage: the increment's notes

Step 5 of `../roadmap_publication_garbage.md`. The prototype is meant to be
the implementation, so this file is the increment's record and there is no
brief. It holds the rulings, what the spec and the log do not carry, and,
once the prototype reports, what was built and measured.

## State, 2026-12-21

Stage reached: ruled in part, and the prototype launched. No spec passage
and no log entry is written yet. They land as a docs commit after the
readings round and before the code.

- The user ruled the cell's shape, the budget, who may wait, a call with a
  finding, the harness writer and the spec's home on 2026-12-21. They are
  "The rulings" below.
- Five questions wait for the prototype's readings. They are "Open for the
  prototype" below.
- The drain's compile increment (`../20261221_drain_compile/`) has its code
  still to land. This prototype's worktree carries that increment's patch,
  and nothing of this one reaches `src/` or `test/` before that code and its
  review's fix are committed. The session `writer-drain` runs that
  increment, and the two sessions tell each other before a gate or a timing
  run.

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

## Open for the prototype

Each comes back as a reading, in the form `../../rules/increment_rules.md`
gives.

- **A value that converts.** `_normalize` converts through a dynamic call,
  since the declared types are a `Vector{Any}`. A value already of its
  declared type can go into the cell at its position's offset, as the
  trace's record is written since D-543. Whether a value that converts, such
  as an `Int` staged to a `Float64` face, is inside the budget depends on
  what a typed path for it costs. A `convert` is user-extensible code, so it
  never runs while the word is busy.
- **The handle's type.** `DeviceHandle` declares `writer::Writer`, so the
  call into the shim is dynamic and the tuple of pairs is boxed. The
  coordinator read this as the source of the 256 B at the call and did not
  measure it. The cure would be D-537's move again, the handle's type
  carrying the writer's.
- **The first `stage!`'s compile.** It takes 83 to 89 ms for a writer of 4
  faces and 507 to 535 ms for one of 300, on the caller's task
  (`../20261221_drain_compile/probes/first_drain.out`). It is measured on
  the new shim. The question then is whether D-544's door compiles a
  writer's stage path too.
- **How a stager waits**, and how `pending` reads one slot.
- **Whether lateness gates.** Step 4 reported it and did not gate it.

## The accepting figures

Proposed by the coordinator, and the tolerances wait for the readings round.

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

- The worktree is `../Redstone.jl-worktrees/staging_garbage/wt`, detached at
  `00dfae79` with `../20261221_drain_compile/patches/prototype.patch`
  applied and the root `Manifest.toml` copied in.
- The prototyper's probes and notes go in
  `../Redstone.jl-worktrees/staging_garbage/probes/` and
  `../Redstone.jl-worktrees/staging_garbage/notes_prototype.md`.
