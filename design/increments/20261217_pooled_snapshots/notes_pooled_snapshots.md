# Publication into pooled snapshots: the increment's notes

Step 2 of `../roadmap_publication_garbage.md`, whose section "C,
publication" holds the rulings. The prototype is meant to be the
implementation, so this file becomes the increment's record and there is no
brief. It takes what the roadmap does not carry.

## State, 2026-12-18: the handover

The coordinating session hands over here, before the cold review, so that
one session launches the reviewer and keeps it through the delta check.

**At the tip.** Everything below is on `master` and nothing is pushed.
`a9d566fd` is the last pushed commit.

| what | commit |
|---|---|
| every call on a device handle is a safepoint (D-539), docs and code | `88670155`, `8031d75b` |
| publication into pooled snapshots (D-540), docs and code | `6120c382`, `9f136952` |
| the simulation's two polled reads are safepoints (D-541), docs and code | `8490d09f`, `3f9d0981` |

The other commits since `a9d566fd` are this record's. At `3f9d0981` the gate
passes with 13 720 assertions and the examples with 344, run by the fixer,
and the battery and the docs build pass.

**What is next, in order.**

1. The cold review, by a fresh high-tier agent, on the charter at the end
   of this file. Its range is `a9d566fd..22f355b6`, the three items of the
   table together. The session `step2-handover` launched it on 2026-12-18
   from `review/prompt.md` and coordinates from here on. The reviewer's
   probes go under `../Redstone.jl-worktrees/pooled_snapshots/review/`, and
   its notes into `review/` here at the close.
   It reported on 2026-12-18, and section 7 holds its findings and the
   user's rulings on them.
2. The fixer landed `1540d980` from `fix/prompt.md` and then `4a26bd04`,
   and the reviewer checked both deltas and found them sound (section 8).
3. The user verifies the diff, then the push. No pin bump is owed, since the
   inspector names no snapshot at `ba01225`.
4. The scratch is cleared and the `../../pending.md` bullet says what is
   left of the item: the roadmap's third item and what it lists as open
   after both steps.

**Where each ruling lives.** The rulings ahead of the launch are in
`../roadmap_publication_garbage.md`, under "C, publication". The launch's
choices L1 to L5 are in section 1, and the rulings on R1 to R14 and on the
simulation's polled reads in section 3. The spec's text is D-539, D-540 and
D-541.

**Recorded nowhere else.**

- The user accepted the landing of the docs and the code by asking for the
  handover to follow it. The review's fix may still change either.

**Open, for the user.**

- Lateness was not read (section 4). A matrix on a quiet machine takes about
  15 minutes: `probes/harness/matrix.sh`, with the two worktrees below.

L2 and `latest(sim)`'s safepoint, open at the handover, are ruled in
section 7. The review answered the three points the coordinator noted on
reading the diff, and the long lines of `src/`.

**The scratch**, all under
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/pooled_snapshots/`:

- `wt`, a worktree detached at `077f45af` with the prototype as an
  uncommitted diff, which is `prototype.patch` here. `base`, a worktree
  detached at `a9d566fd`, untouched. Both go by `git worktree remove` at the
  close. Neither holds anything this folder lacks, except the two
  trajectory dumps.
- `probes/`, `logs/`, `notes_prototyper.md` and the two patch files of the
  revision round. The probes and the notes are copied here.
- `mut`, a plain copy of `wt` that `probes/mutants.sh` rewrites for each
  mutant. It is no worktree and goes by its path.
- `wt_review`, the reviewer's worktree, detached at `22f355b6`, and
  `review/`, its probes, logs and notes, copied here less `mut_tree`, its
  copy of the tree for mutants.
- `fix/`, the fixer's mutant scripts and logs.
- The older `../Redstone.jl-worktrees/publication_garbage/`, the analysis's
  four worktrees, which the roadmap keeps until step 2's rulings land. They
  have landed, so it can go at the close, on the user's word.

**The agents.** The prototyper, its successor and the fixer have all
reported, and a new session cannot resume them. The cold reviewer runs
under the session `step2-handover`, which alone can resume it.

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
    the hung probe, and section 5's probes.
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
- **The simulation's two polled reads are safepoints too**, ruled by the
  user on 2026-12-18 on the probe of section 5. D-532 allows `latest(sim)`
  and `lifecycle(sim)` beside a run, and neither goes through a handle. A
  script that spins on one of them inside a function, without allocating,
  hangs the first collection as the device's loop of R1 did. Each calls
  `GC.safepoint()`. The other six calls D-532 allows need nothing: the five
  control verbs take a lock and are not polled, and `show` allocates. It
  lands as its own commits after step 2's code, by the same fixer, with a
  test in a child process.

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
`safepoint/prompt.md`. Its probes are in `safepoint/probes/`, with the
prototyper's bounded runs on the base and its cost probe. The probe that
first hung is `probes/race.jl`.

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

**The simulation's polled reads, landed as `8490d09f` and `3f9d0981`.**
`lifecycle(sim)` and `latest(sim)` each call `GC.safepoint()` first, in
`latest` outside the plane's lock. D-541 amends D-539, with a paragraph in
§12.6 and a sentence in §11.6.

- The test, in `test_lifecycle.jl`: a function that polls `latest` or
  `lifecycle` beside a run lets a collection in. Each read runs in its own
  child on three threads. The spin runs inside a function and counts its
  polls, and the collector's task waits for the count before it asks for a
  collection.
- The mutant of `lifecycle`'s safepoint is red at the bound after 2 min.
- **The mutant of `latest`'s safepoint survives.** Since `9f136952` the
  call takes a lock, it is no longer inlined into its caller, and a call
  that is not inlined lets the collector in. The table above was measured
  before that commit, when `latest(sim)` was one atomic load. The line is
  kept as ruled, since the spec states the property and the test pins it.
  It guards the property if the call ever inlines again (`inspect_latest.jl`).
- A safepoint is also where a pending interrupt is delivered. Every call of
  `lifecycle` inside the framework is a service's entry check or sits in
  `run!`'s masked `finally`, so no new point of delivery appears inside a
  frame.
- The gate passes with 13 720 assertions, the two new ones included, and
  the examples with 344.

**Left alone by the fixer.** Appendix A's device loop idioms do not carry
the rule on the stretch between two calls, which goes with the guide's note.
A probe's `sleep(1)` on another task did not return while thread 1 spun,
which was not pursued.

## 6. The revision round, 2026-12-18

The successor moved the prototype onto `077f45af`, which carries the
safepoint's fix. The shape did not change.

- The prototype's log entry is D-540, with 75 citations renumbered in the
  patch before it was applied. D-539 stands word for word.
- The conflicts were insertions at one spot each, and both sides stay: the
  Design line of `loop`, the log's index row, its entries and its link
  definitions, and the spec's link definition. `loop`'s docstring keeps both
  paragraphs.
- D-540's rationale gained one sentence: a take that skips its copy still
  passes the safepoint of every call on a handle (D-539).
- The gate passes with 13 718 assertions, the prototype's 13 717 and the
  fix's one, and the examples with 344. The battery and the docs build pass.
- With the fix under it, the race probe ran its device loops with no
  safepoint of their own: 20 000 frames, 2.4 million takes on a polling
  device, none torn, and no hang.
- The coordinator's review of the merged docs found one error, which the
  successor corrected. §11.2 gave "23 tables, 1.9 MB" for twenty devices,
  which is the pool alone. The handles own 20 more, 3.5 MB in all at 10 240
  cells. The roadmap's ruling carries the pool's figure.

## 7. The cold review, 2026-12-18

One fresh high-tier agent reviewed `a9d566fd..22f355b6` from
`review/prompt.md`, in a worktree detached at `22f355b6`. Its report is
`review/report.md`, with its notes, probes, mutant scripts and logs beside
it. It reported at 275k tokens of context.

**The verdict.** The protocol is sound. The reviewer found no interleaving
in which the loop writes a snapshot a take is copying, and nothing a reader
holds changes under it. The gate passes with 13 720 assertions and the
examples with 344, and the battery, `comment_check.jl` and the docs build
pass. The defects are in the tests and the docs.

**The findings**, all accepted by the user on 2026-12-18 on the
coordinator's recommendations:

- **F1. Four behaviours no test pins**, each with a surviving mutant and a
  check in `review/probe_gaps.jl`: `latest(sim)`'s skip by the publication
  count across two doors, the take's copy of `frame`, the take's copy of
  the pacer record, and the loop's fallback when no pooled snapshot is
  free. The four checks join the suite.
- **F2. The test that two tasks in `latest(sim)` go one at a time passes by
  timing.** It takes the form of `review/probe_lock_park.jl`, which waits
  until the second task sits in the lock's queue. The form reads
  `ReentrantLock`'s internal fields, so a Julia release that moves them
  breaks the test with an error.
- **F3. `capture_snapshot!`'s comment** says the loop copies through it.
  The take alone does.
- **F4. D-539's bold rule claims more than the code does.** Seven calls on
  a handle store the heartbeat and so pass the safepoint. `binding(handle)`,
  `stop!(handle)` and `peek` on a view that is not live pass none. Ruled:
  each of the three calls `GC.safepoint()` itself, so the rule holds with
  no exception, and §11.6, D-539 and `loop`'s docstring say which calls
  pass it with the heartbeat and which alone.
  - Rejected: the rule narrowed to the seven primitives. A device author
    would then carry the list, and D-539 rejected the safepoint in
    `running` alone for the same reason.
- **F5. §11.2's "The exchange is wait-free in both directions"** no longer
  holds for a reader. The sentence says that the loop never waits for a
  reader, that a take retries only when a publication falls between its
  two loads, and that `latest(sim)` waits only for another inspection.
- **F6. D-541 counts eight calls under D-532**, which lists nine. `stage!`
  is the one left out, and it allocates.
- **F7. Two locals of the new tests**, `stale` and `state`, share their
  names with imported functions.
- **F8. Leftover wording**: the gloss of a snapshot in
  `../../tools/gloss_table.md`, a sentence in each of the event visibility
  and frame walkthroughs, and the name of a testset in `test_dataplane.jl`.
- Three nits land with them: the lost paragraph break of `Snapshot`'s
  docstring, and the comments of `_hold!` and of `copy`.

**Ruled beyond the findings**, by the user on 2026-12-18, each on the
reviewer's reading and the coordinator's recommendation:

- **The simulation's slot is a field of the plane**, and stays in the
  slots' list. `latest(sim)` then reads no vector outside a lock and rests
  on no order. It amends R10. The reviewer found no fault under D-532 in
  the read as built, since `attach!` is refused during a run.
- **`_status!` no longer resizes.** The door sizes each snapshot's vector
  of records, and the mutant without the resize survives the full suite.
  The line would turn a sizing fault at the door into an allocation inside
  a run. It amends R6.
- **User code reads a snapshot's fields and never assigns them**, stated in
  `Snapshot`'s docstring. `latest(sim)` hands one object to every caller
  until the next boundary, so an assignment shows in the other callers and
  in `show`. It amends R14.
- **A take stores the publication count last.** A throw between the count
  and the table would make later takes skip their copy until the next
  publication. No test can pin the order, so its mutant is an accepted
  survivor.
- **`latest(sim)`'s safepoint stays**, redundant as it is on this tree. It
  costs about 1 ns and guards the property if the call ever inlines.
- **L2 is ratified**: the three configurations whose devices are none or
  the GUI stand-in must show no collection, and the two churn rows are
  read against the base.

**The reviewer's mutants.** Three of its own turn red. Four survive as the
missing tests of F1, and one as the redundant resize. Five more survive
because only a concurrent schedule can show them, and are accepted: a slot
emptied before the copy, in the take and in `latest(sim)`, the scan ahead
of the store of `latest`, the slot's store weakened to release, and
`latest(sim)` on a handle's slot. `review/mutants_review.out` holds the
results.

**Not taken up.** Lateness is still not read. The replay costs about 22 B a
boundary of halt distance on both trees, which predates the increment.

## 8. The fix and the check of its delta, 2026-12-18

**The fix, `1540d980`.** A fresh high-tier agent landed twelve of the
thirteen fixes of `fix/prompt.md`. Its report is `fix/report.md`. The gate
passes with 13 730 assertions, ten of them new, and the examples with 344.

- Each new test turns red under its mutant, two excepted. The safepoints of
  `stop!(handle)` and `peek` survive their own removal, since neither call
  inlines. Both lines stay, as `latest(sim)`'s does.
- The field is `sim_hazard`. The mutant that leaves it out of the slots'
  list survived the tests of `cda71f94` and is red under the new ones.
- The sweep of F8 corrected two more spec sentences, in §11.1 and in
  Appendix B.
- F5 cites D-540, since D-023 still has "wait-free both ways".
- `_assert_attached(handle)` passes no safepoint. It is internal, and its
  two callers store the heartbeat right after it.

**The resize did not land with it.** One test reaches `_status!` with a
vector of another length: the wait test of §12.3 in `test_devices.jl`
attaches a device and then publishes by hand with an empty roster.

- The coordinator ruled that the test pass the plane's roster. That broke
  the test, and the fixer reverted it. `_status!` takes `control.wake` for
  each rostered entry before `_install!` stores `latest`, and the test holds
  that lock to pin the store ahead of the count.
- Ruled by the user on 2026-12-18, on the reviewer's probe
  `review/delta_open_point.jl`: the test detaches its device before the
  door, so the door sizes the pool for the roster the hand publication
  passes, and the resize goes. A detached handle's reads stay legal (D-244).
  - Rejected: the resize kept, which serves a state the framework never
    produces. The test left as it is, which then publishes a stale record.

**The check of the delta.** The reviewer, resumed, checked `1540d980` and
found every fix as ruled. Its report is `review/delta_report.md`. It ran
seven mutants again, all red, and the routed row passes with 1952
assertions. With both calls forced inline and their safepoints removed,
the children of `stop!` and `peek` still exit, so the two tests pin the
property and not the line. Three findings, accepted by the user on
2026-12-18:

- **N1. §11.1's first binding rule no longer fits.** The bold rule stays
  for the staging cells and for publication's store of `latest`. One
  sentence says that a take follows §11.2's hazard protocol. The memory
  order "release/acquire" goes. The sentence on reclamation covers staged
  batches alone. D-022 takes an annotation that points to D-540.
- **N2. D-539's example** glosses `latest(handle)` as "a heartbeat and an
  atomic load". It is a take.
- **N3. `parked_on` duplicates `parked_in`** of `test_devices.jl`. The lock
  test uses the second.

**The second commit, `4a26bd04`**, by the same fixer, resumed. Its report
is `fix/report2.md`. The gate passes with 13 730 assertions and the
examples with 344.

- The wait test of §12.3 detaches its device before the door, and
  `_status!` no longer resizes. A full run with a length assertion in
  `_status!` passes, where the assertion fired in that one testset before
  (`fix/mutants_fix.out`, `status_length_check`).
- The door's sizing is pinned by the prototyper's mutant of a wrongly
  shaped pooled snapshot. It fails the two checks of the records' length in
  `test_dataplane.jl` and, with the resize gone, raises five errors in the
  log's rows. A sizing fault at the door is now loud.
- N1 to N3 as ruled. D-022 carries an annotation dated 2026-12-18.
- Beyond the ruling, D-540's Position reads "Amends D-022 and D-023" and
  its Spec field gains §11.1, to agree with that annotation.

**The check of the second delta.** The reviewer found `4a26bd04` sound,
with nothing to fix. Its report is `review/delta2_report.md`. The routed
row passes with 1952 assertions and the battery passes. The mutants of the
door's shape and of the lock are red. The two changes to D-540 are right
by the log's rules. Its one optional nit, a comment in `_status!` that
points to `_fill_pool!` for the length it writes into, landed on the
user's word as `c5f24d53`. The gate passes on that tip with 13 730
assertions.

**The arc for the user's verification.** `a9d566fd..4a26bd04`. The fix
alone is `22f355b6..4a26bd04`: 132 lines added and 37 removed in `src/`
and `test/`, and 65 and 45 in the spec, the log, the companions and the
gloss table.

## The shape built

```julia
mutable struct Snapshot{ST<:SignalTable}
    t::Float64; frame::Int; boundary::Int; counter::Int
    const table::ST
    const build::Build
    status::FrameworkStatus        # its writers vector is the snapshot's own
end
mutable struct HazardSlot{ST<:SignalTable}
    @atomic held::Union{Nothing,Snapshot{ST}}
end
mutable struct DataPlane{ST<:SignalTable}
    …
    const pool::Vector{Snapshot{ST}}
    next_pooled::Int
    const sim_hazard::HazardSlot{ST}        # latest(sim)'s slot, also in hazards
    const hazards::Vector{HazardSlot{ST}}   # every slot the loop scans
    const inspection::ReentrantLock
    inspected::Union{Nothing,Snapshot{ST}}  # the copy latest(sim) last returned
    …
end
mutable struct DeviceHandle{B,G,ST}
    … const hazard::HazardSlot{ST}; const snapshot::Snapshot{ST} …
end
```

- `src/table.jl`: `capture_table!(table, source)` copies each block. The
  restore in `src/checkpoint.jl` calls it in place of its own loop.
- `src/dataplane.jl`: `Snapshot` is mutable. `copy(::Snapshot)` makes a
  table and a vector of records of its own. `capture_snapshot!` copies one
  snapshot into another. `_hold!` is the reader's half of the protocol: it
  stores the slot and loads `latest` again, both sequentially consistent,
  until the two agree. `take_snapshot!` holds, copies unless the counts
  match, and empties the slot.
- `src/roster.jl`: the plane's five new fields. `_install!` is the loop's
  half: it stores `latest`, then scans the slots and points `next_pooled` at
  a snapshot that is neither `latest` nor named, and adds one when none is
  free. `_fill_pool!` replaces a pooled snapshot whose record count no
  longer fits and grows the pool to the roster and three more.
- `src/devices.jl`: the handle's slot and snapshot. `latest(handle)` beats
  the heartbeat and takes.
- `src/sim.jl`: `attach!` makes the slot and the handle's snapshot.
  `publish!` writes `pool[next_pooled]` in place, installs it, hands it to
  the log and wakes the waiters. `_status!` writes the snapshot's own vector
  of records. `latest(sim)` takes under the plane's lock and keeps its copy.
  `_published` reads in place for `_record`, `_stop_hit` and
  `_report_join_timeout!`. `_open_run!` fills the pool.
- The docs: D-540, a rewritten binding rule and five new paragraphs in
  §11.2, the rule on a quiet boundary in §9.8, sentences in §11.6, §12.3 and
  §12.6, the glossary's entries for the snapshot and `latest`, and the word
  "immutable" removed wherever it described a snapshot, the gloss "(the
  immutable per-boundary publication)" above all. A caveat for tests in `../../rules/code_rules.md`, and `copy` on
  the API page.

The sketch above and the list below give the shape after the review's fix.
The fix added the plane's `sim_hazard`, the safepoints of `binding`,
`stop!(handle)` and `peek`, and the store of the publication count last in
a take, and it removed the resize of `_status!` (sections 7 and 8).

## What the tests pin

The table is the prototype's. The review's fix added the pins of section
7's F1, the three safepoint children and the parked form of the lock test,
with their mutants in `fix/mutants_fix.out` and `fix/mutants_child.out`.

Nine testsets in `test_dataplane.jl`. `probes/mutant.py` applies each mutant
alone, and `probes/mutants.out` holds the results. All 15 turn red.

| property | mutant |
|---|---|
| a quiet publication allocates nothing with devices attached | the status vector allocated at each publication |
| the loop never writes a snapshot that `latest` or a slot names | the scan ignores the slots; the scan may pick `latest`; the reader does not reload; the reader names nothing; `attach!` registers no slot |
| a device's snapshot is one object across takes, whole at each | the take lends the pooled snapshot |
| a snapshot from `latest(sim)` or `copy` never changes | the copy shares the vector of records; `latest(sim)` lends the pooled snapshot |
| `latest(sim)` returns the same copy until a new boundary | a copy at every call |
| the pool holds a snapshot a rostered device and three more, and a second door adds none | the pool one short; the door keeps a snapshot of the wrong shape |
| a detached handle's take stays legal and pins nothing | the take leaves its slot named |
| two tasks in `latest(sim)` go one at a time | the lock dropped |
| a requester that never holds adds nothing to a frame, in `test_localization.jl` | `_stop_hit` through the public `latest(sim)` |

The race test runs on one task. Two quiet frames leave `latest` among the
two lowest free snapshots, so the loop would write it next unless a slot
names it. Two broken takes defined in the test file, one that names nothing
and one that does not reload, are each shown rewritten.

Five sites changed for the contract. Four in `test_devices.jl` compared a
device's snapshot with `latest(sim)` by identity and now compare publication
counts. The pin of a quiet publication's bytes in `test_diagnostics.jl` now
reads 0 B.

## Bookkeeping

- The docs commit: `../../spec.md`, `../../log.md` with D-540,
  `../../rules/code_rules.md`, and the roadmap, which says that step 2
  landed and corrects the memory figure.
- The code commit: the six files of `src/`, the three of `test/` and
  `docs/src/api.md`.
- `../../pending.md`: the bullet names the review as next, and after the
  review's fixes what is left of the item.
- The inspector names no snapshot at `ba01225`, so no pin bump is owed.

## Out of scope

- The simulation's two polled reads as safepoints, which land beside the
  increment as their own commits (section 3).
- How the loop wakes its devices, and the loop's own waits on
  `control.wake`, both open in the roadmap.
- Device-side garbage and the diagnostic records' garbage.
- The roadmap's third item, two spec corrections from prototype A.
- Lateness on a quiet machine, and every figure on Linux.
- Appendix A's device loop idioms and the guide's note for device authors.

## The cold review's charter

An open-mind review of the whole increment, docs and code, by an agent that
took no part in it, with the safepoint's fix `8031d75b` and its extension
to the simulation's polled reads in its range. Empty is acceptable. Beside its own questions:

- Is there an interleaving in which the loop writes a snapshot that a take
  is copying? Look at the pick ahead of the next publication, a door that
  replaces a pooled snapshot while a detached handle's task takes, a
  restore, a trim commit and a replay, and a throw or an interrupt inside a
  take.
- Does anything a reader holds change under it: the table, the vector of
  records, a `recent` vector, across a noisy boundary, a door and a roster
  change?
- Does a quiet publication allocate anywhere the tests do not look: the
  first boundaries after a roster change, after a restore, under replay?
- `latest(sim)` reads the first slot of a vector that `attach!` may grow
  from another task. Is that a fault under D-532?
- The test that two tasks in `latest(sim)` go one at a time asserts that a
  spawned call has not finished within 0.2 s. Can it be made to park on a
  condition?
- `_status!` resizes a vector the door has already sized. Is the door's
  replacement or the resize redundant?
- `Snapshot`'s fields are assignable by user code. Does any path rely on a
  user not doing so, beyond the contract?
- Do the spec, D-540, the docstrings, the companions, the tutorial and the
  README say the same thing? Does any sentence still call a snapshot
  immutable, or let a device keep one across a take?
- The safepoint's test: can it pass with the fix removed on a slow machine,
  and does its bound of 120 s hold on CI?
- Several added lines of `src/` run past the width of their neighbours, in
  `roster.jl`, `sim.jl` and `dataplane.jl`. Do `comment_check.jl` and the
  code rules accept them?
- Revert each change of behaviour alone and name a mutant no test catches.

It runs the gate on the Julia floor of `Project.toml`.

## Where the record's files are

- `prototype.patch`, the prototype's diff over `077f45af`, after the
  revision round. `prototype/` holds the two prompts and the prototyper's
  notes, which the successor continued as milestones 5 and 6.
- `probes/` holds the probes with their outputs, the mutant scripts, and
  `harness/` with the paced matrix's script, its raw output `matrix.txt` and
  the tabulator. The two trajectory dumps of `bitid.jl`, 0.7 MB each, are
  not kept, and the probe produces them again.
- `safepoint/` holds the fixer's prompt and its probes.
- `review/` holds the reviewer's prompt, its three reports, its notes, its
  probes and mutant scripts with their results, and the logs. The files of
  the two delta checks carry the prefixes `delta_` and `delta2_`.
- `fix/` holds the fixer's prompt, its two reports, its mutant scripts with
  their results, its probes and the logs, the two gates' among them.
