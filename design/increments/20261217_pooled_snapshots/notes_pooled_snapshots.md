# Publication into pooled snapshots: the increment's notes

Step 2 of `../roadmap_publication_garbage.md`, whose section "C,
publication" holds the rulings. The prototype is meant to be the
implementation, so this file becomes the increment's record and there is no
brief. It takes what the roadmap does not carry.

## State, 2026-12-18

- The prototype is built in its worktree and reported. Nothing is built in
  the real tree. Its gate passes with 13 717 assertions, the base's 13 669
  and 48 new ones, and the examples with 344.
- The prototyper stopped at its context limit with six measurements not
  run. A successor runs them from `prototype/prompt_successor.md`: inference
  and allocation on both trees, the trajectories bit for bit, the docs
  build, what `show(sim)` pays, first use, and the paced matrix, which
  decides the third accepting figure.
- The prototyper's prompt is `prototype/prompt.md`.
- The scratch is `../Redstone.jl-worktrees/pooled_snapshots/`: `wt`, the
  prototype's worktree, `base`, an untouched worktree at the same commit for
  the comparisons, `probes/`, `logs/` and `notes_prototyper.md`.
- The probes behind the protocol's ruling were already in `probes/` here.
- R1 is ruled, in section 3. Its fix lands as its own commits ahead of the
  increment, by a fixer working in the real tree.
- R2 to R14 are accepted as built, and the four accepting figures pass, by
  section 4.
- R1's fix is landed as `88670155` and `8031d75b`, by section 5, and not
  pushed.
- Next: the revision round, which moves the prototype onto the fix and
  makes its log entry D-540, and the user's ruling on the simulation's two
  polled reads.

## 1. The launch, 2026-12-18

The user asked for step 2's launch and is present, so the readings go to
the user. What the coordinator chose at the launch, for the user's review:

- **L1. The prototyper drafts the docs commit in its worktree.** The spec's
  edits, the log entry and the pages under `docs/` come back in the
  prototype's diff. The coordinator reviews them and lands them as the docs
  commit ahead of the code, after the readings round. The last increment did
  the same (`../20261218_table_type/notes_table_type.md`, C1).
- **L2. How the third accepting figure is read.** The roadmap has "No
  collection runs in any of the report's five configurations, with quiet
  devices and the log on". Two of the five carry the churn device, which
  allocates 20 MB a second by design, so no tree can run them without a
  collection. The prompt reads the figure so: all five run, the three whose
  devices are none or the GUI stand-in must show no collection, and the two
  churn rows are reported against the base. The user may read it otherwise.
- **L3. Step 3's two spec corrections stay out.** The roadmap's third item
  corrects §9.8 and §12.2 from prototype A, whatever is ruled on the first
  two. It is not part of this increment.
- **L4. What the prototype measures beyond the four figures.** A
  publication's bytes and time at four table sizes, the take's and
  `latest(sim)`'s cost, the loop's longest publication beside readers that
  take without a pause, inference and allocation as on the base,
  trajectories bit for bit against the base, first use, the pool's memory
  from door to door, and every site that holds a snapshot across a take.
- **L5. Out of scope.** How the loop wakes its devices and the loop's own
  waits on `control.wake`, both open in the roadmap. Device-side garbage and
  the diagnostic records' garbage.

The seams the prompt names for a reading: the status of a pooled snapshot,
what each copy copies, which fields of `Snapshot` are mutable, a handle
before any publication and across doors, the slots' list, the simulation's
slot and lock, the pool's home and the door's fill, the two functions that
hold the four sequentially consistent accesses, the race test and its
broken variant, the two copy functions, the log's argument, the tests that
change, and the docstrings.

## 2. The prototype's report, 2026-12-18

The prototyper reported at 405k tokens of context. It found nothing against
a ruling. The loop's in-place read and the simulation's lock hold as ruled.

**The accepting figures so far.** The gate and the examples pass. A warm
`publish!` with four devices allocates 0 B at 640, 2048, 10 240 and 40 960
cells, quiet and with one writer reporting, where the base allocates 7248
to 329 808 B. The race test passes on one task with a forced schedule, and
its two broken takes, defined in the test file, are each shown rewritten.
The third figure waits for the paced matrix.

**The finding.** A device whose loop calls `latest(handle)` without a pause
and without allocating never reaches a safepoint, since compiled code has
none at a loop's back edge. The first collection any thread asks for then
waits forever, and the process hangs. The prototyper's race probe hung so,
and the coordinator's `sample` of the process showed one thread in
`jl_gc_wait_for_the_world` and one spinning in the device's loop. The base
hangs the same way, by a bounded run of the same device on the untouched
tree. One `GC.safepoint()` a take costs 1.3 ns. Nothing is built for it.

**The readings**, each for the user's ruling:

- **R1. Whether a handle's call is a safepoint**, the finding above. Not
  built. The candidates are a `GC.safepoint()` in the take or in `running`,
  and a sentence in the device contract that a loop must wait, yield or
  allocate.
- **R2. The loop picks its next snapshot ahead.** `_install!` stores
  `latest` and then scans the slots for a snapshot that is neither `latest`
  nor named, which the next publication writes. The writer's two
  sequentially consistent accesses then sit in one function. Rejected: the
  pick at the start of `publish!`.
- **R3. A take that finds no new publication skips the copy**, by the
  publication count. It costs 41 ns against 1.33 µs for a copy at 10 240
  cells. Rejected: a copy at every take.
- **R4. The pool's home is `DataPlane`.** Rejected: `Published`, which holds
  nothing the loop owns.
- **R5. A door replaces a pooled snapshot whose writer count no longer fits
  the roster.** Rejected: a resize, which is unsafe on a snapshot that
  `latest` or a slot names.
- **R6. Each snapshot owns its vector of writer records**, which
  publication rewrites in place. `FrameworkStatus` and `WriterStatus` keep
  their shapes. A noisy boundary allocates its `recent` vector at the drain,
  and no `recent` vector is reused.
- **R7. A take, `latest(sim)` and `copy` each copy the table and the vector
  of records**, and share the records and their `recent` vectors.
- **R8. A take returns `nothing` before any publication.** Between two runs
  a handle's snapshot holds its last take. A detached handle's take returns
  the newest publication and leaves its slot empty.
- **R9. `attach!` alone appends to the slots' list**, in `built` or
  `stopped`, so no publication overlaps the append.
- **R10. The simulation's slot is the list's first**, taken under a
  `ReentrantLock` of the plane.
- **R11. The names.** `HazardSlot`, `hazard` and `hazards`, since `slot`
  already names a claim's position in `devices.jl` and a log's slot in
  `dataplane.jl`. `capture_table!` is kept, though the restore calls it too.
  Rejected for the second: `copyto!` on two tables.
- **R12. `publish!` hands the log the pooled snapshot with no assertion.**
  It stays the one dynamic call and allocates nothing.
- **R13. `_hold!` takes its starting value as an optional third argument**,
  which the race test uses to place a publication between the first load
  and the slot's store. `src/` then holds no switch for the test.
- **R14. `Snapshot`'s time, counters and status are mutable fields**, so
  user code can assign them. Nothing in `src/` writes one outside the take
  and the loop.

**Figures reported.** A publication at 10 240 cells takes 1.21 µs, against
1.42 µs on the base. A take with its copy takes 1.33 µs there, and
`latest(sim)` on a new boundary 1.5 µs and one table of 84 048 B. Beside
four devices that took 611 million times in 10 s, the loop's longest
publication was 40 µs, and 14 µs with no reader. The pool holds 3, 4 and 23
snapshots for rosters of 0, 1 and 20 devices, the same after three doors
and after a detach. All 15 mutants turn red. Five test sites changed, the
four in `test_devices.jl` that compared a device's snapshot with
`latest(sim)` by identity and the pin of a quiet publication's bytes in
`test_diagnostics.jl`.

**Noted by the coordinator on reading the diff**, for the cold review:

- `latest(sim)` reads the first slot of a vector that `attach!` may grow
  from another task.
- The test that two tasks in `latest(sim)` go one at a time asserts that a
  spawned call has not finished within 0.2 s. The built code cannot fail it,
  but its mutant is caught only if the spawned task is scheduled in time.
- `_status!` still resizes the vector the door has already sized.

## 3. The readings round, 2026-12-18

- **R1 is ruled: every call on a handle is a safepoint.** `_beat!` calls
  `GC.safepoint()` before it stores the heartbeat. Every call on a handle
  already beats the heartbeat, at seven sites, so a loop that touches its
  handle lets the collector in. A loop that never touches it already breaks
  the contract, which has it check `running`, and its heartbeat reads stale
  after 2 s.
  - It lands as its own docs commit and code commit ahead of the
    increment, since the base has the fault. The log entry takes D-539, and
    the prototype's drafted entry becomes D-540 in the revision round.
  - Its test runs a device that spins on its handle beside a forced
    collection, in a child process under a timeout, since a hang stops the
    process that would report it.
  - §11.6 and `loop`'s docstring state the general rule: a device's longest
    stretch of code without a safepoint is added to every collection pause
    the process sees.
  - Rejected: the safepoint in `running` alone, which misses an inner loop
    that polls without checking it. The safepoint in the take alone, which
    misses a loop that never takes. A sentence in the contract alone, which
    leaves a silent hang that no diagnostic reports and the join timeout
    cannot end. A watchdog inside the process, which cannot run once a
    collection is pending, since every other thread is parked.
  - No mechanism forces a safepoint on a compiled loop, since Julia's
    collector is cooperative. What stays in the author's hands goes into
    the guide's note for device authors, which `../../pending.md` owes.
  - The evidence: `probes/race_hang_sample.txt`, the coordinator's sample of
    the hung probe. The prototyper's probes `race.jl`,
    `race_base_nosafepoint.out` and `safepoint_cost.jl` are in the scratch
    until the record takes them.
  - Not checked, both from the coordinator's memory: that compiled Julia
    functions carry a safepoint at entry, and that Julia 1.12 added the flag
    `--timeout-for-safepoint-straggler`. The fixer checks both.

- **R2 to R14 are accepted as built**, by the user on 2026-12-18, on the
  coordinator's recommendations. On three the coordinator gave a reason
  beyond the prototype's:
  - R5. A door's replacement allocates a table after a roster change, and
    never in a run.
  - R11. The spec says "hazard slot" where the roadmap says "slot".
  - R13. The optional argument of `_hold!` is the price of a race test that
    is forced on one task and passes by no timing.
- **Open, put to the user on 2026-12-18.** D-532 allows `latest(sim)` and
  `lifecycle(sim)` beside a run, and neither goes through a handle. A script
  that spins on one of them without allocating has the shape of the device's
  loop of R1. The fixer probes whether it hangs.

## 4. The successor's figures, 2026-12-18

The successor ran the six measurements handed on, and edited nothing in the
prototype. Its figures and commands are in the prototyper's notes, under
"Milestone 5".

**The accepting figures.** All four pass.

1. The gate passes with 13 717 assertions and the examples with 344.
2. A quiet publication allocates 0 B with devices attached, by the warm
   `publish!` of section 2 and by the paced rows below.
3. The prototype ran no collection in any of its nine runs of the three
   configurations whose devices are none or the GUI stand-in, by the reading
   of L2. The base ran 302 to 312 in each.
4. The race test passes and its broken takes fail.

**The paced matrix.** 30 runs of 20 s at 10 240 cells and 1 kHz, three
repeats, the two trees interleaved. Medians:

| configuration | collections, base | collections, prototype | B a frame, base | B a frame, prototype |
|---|---|---|---|---|
| `log=off device=none busy=0.5` | 312 | 0 | 99 248 | 0 |
| `log=on device=gui busy=0.5` | 303 | 0 | 100 171 | 645 |
| `log=small device=gui busy=0.8` | 305 | 0 | 100 164 | 644 |
| `log=off device=gui+churn busy=0.8` | 382 | 92 | 133 217 | 33 502 |
| `log=small device=gui+churn busy=0.8` | 387 | 92 | 133 298 | 33 374 |

Neither tree ran a full collection. The 645 B a frame are the GUI
stand-in's own JSON. The harness is step 1's, with an alarm around each run
and no other change. The GUI stand-in keeps its handle's own snapshot and
rendered as often on both trees.

**Lateness is not read.** The machine carried a terminal, a browser and a
music stream, with a load average of 2 to 3, and one docs check of the
coordinator's fell inside the matrix. Both trees show stalls of several
milliseconds, the prototype in runs with no collection at all: 31.7 ms in a
deviceless run, and 5.3 ms with 21 re-anchors under the small log. They
follow the machine and not the collector.

**The rest.**

- Trajectories are bit-identical with the base, 23 670 lines a tree, a
  device that gathers at every frame and a localized stop included.
- Inference is the same on both trees. Allocation differs in three places.
  `publish!` goes from 1344 B to 0 B on the probe's model. `latest(sim)` on
  a new boundary goes from 0 B to 1344 B, its copy. A paced run with a
  device that waits and gathers goes from 1403 B a frame to 0 B.
- The docs build passes from the prototype's tree.
- First use, ten fresh processes a tree, medians: the first simulation with
  its run takes 1.135 s against 1.116 s, and the first attach with a paced
  run 0.714 s against 0.701 s. The package precompiles in 15.1 s on both.
- The `text/plain` show of a simulation calls `latest(sim)`, so after a new
  boundary it copies a table, 83 kB and about 1.9 µs more at 10 240 cells.
  The compact show does not.

## 5. The safepoint's fix, 2026-12-18

The fixer landed R1 in the real tree as two commits, from
`safepoint/prompt.md`. Its probes and the prototyper's are in
`safepoint/probes/`.

- **The docs, `88670155`.** D-539, a paragraph in §11.6 with the rule in
  bold and the general rule beside it, and a pointer in §12.2.
- **The code, `8031d75b`.** `_beat!` calls `GC.safepoint()` before it stores
  the heartbeat, and `loop`'s docstring states the general rule.
- **The test**, in `test_devices.jl`: a loop that polls its handle without a
  pause lets a collection in. A child process on three threads runs a device
  that spins on `running` and `latest(handle)` with no allocation, calls
  `GC.gc()` once the device has read a snapshot, and exits 0. The parent
  waits 120 s at most and kills a child that outlives it.
  - The mutant, the safepoint removed, is red at the bound after 2 min. Run
    alone under it, the child hung three times in three (`child.jl`,
    `mutant_suite.out`).
  - The first form of the test stayed green under the mutant. It asked for
    the collection after a count of boundaries, and the collection slipped
    in while the device's `loop` was still compiling, which passes
    safepoints. The test now waits for the device's own reading.
- **The routed runners pass**, 1892 assertions in the seven files of the
  data plane's row (`routed.out`). The battery and the docs build pass.

**The two facts checked.**

- A loop whose body calls a function that is not inlined lets a collection
  in, and the same loop with the call inlined hangs it (`fact1c.jl`,
  `fact1d.jl`). The unoptimized code of a function shows a safepoint at its
  entry, and the optimized code shows none, so the mechanism is not
  established. Neither the spec nor a docstring states it.
- `--timeout-for-safepoint-straggler <seconds>` exists from Julia 1.12. On
  the hung device it prints, every so many seconds, the thread that failed
  to reach a safepoint and its backtrace, and the process still hangs. It is
  the diagnostic for the guide's note.

**The same hang outside a device**, probed and not fixed (`script_spin.jl`).
With the fix in and no device attached, a task spins beside a paced run
while another asks for a collection:

| the spin | inside a function | a top-level loop over a global |
|---|---|---|
| `latest(sim).t < 3.0` | hangs | no hang |
| `lifecycle(sim) === :running` | hangs | no hang |

A top-level loop over a global that is not `const` dispatches dynamically,
which reaches safepoints. The ruling on these two reads is the user's and is
open.

**Left alone by the fixer.** Appendix A's device loop idioms do not carry
the rule on the stretch between two calls, which goes with the guide's note.
A probe's `sleep(1)` on another task did not return while thread 1 spun,
which was not pursued.
