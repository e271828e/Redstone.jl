# Publication into pooled snapshots: the increment's notes

Step 2 of `../roadmap_publication_garbage.md`, whose section "C,
publication" holds the rulings. The prototype is meant to be the
implementation, so this file becomes the increment's record and there is no
brief. It takes what the roadmap does not carry.

## State, 2026-12-18

- The prototype is in flight, launched at `a9d566fd`. Nothing is built in
  the real tree.
- The prototyper's prompt is `prototype/prompt.md`.
- The scratch is `../Redstone.jl-worktrees/pooled_snapshots/`: `wt`, the
  prototype's worktree, `base`, an untouched worktree at the same commit for
  the comparisons, `probes/`, `logs/` and `notes_prototyper.md`.
- The probes behind the protocol's ruling were already in `probes/` here.
- Next: the prototyper's report, then the readings round with the user.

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
