# Publication into pooled snapshots: the rulings ahead of the increment

The rulings of step 2 of `../roadmap_publication_garbage.md`, C, publication.
They stood in that roadmap until 2026-12-20 and moved here whole when it was
pruned. The text is as it stood, and only its relative paths changed. Where
it says "this file" it means the roadmap. The increment's record is
`notes_pooled_snapshots.md`, and the design content is D-539, D-540 and
D-541.

2. **C, publication.** It removes the last per-frame garbage of a quiet
   run. It rewrites D-023's binding rule and moves "preallocated snapshot
   rings" from rejected to adopted. The protocol is ruled:
   - **How the loop knows a snapshot is free.** Ruled on 2026-12-17. Each
     handle owns one hazard slot, as in the prototype. A take names the
     snapshot in the slot and loads `latest` again, and the loop rewrites a
     snapshot that neither `latest` nor any slot names. The loop never waits
     for a take.
     - Rejected: a take under `control.wake`'s lock, with a reader count on
       each snapshot. It is simpler to argue, it needs no list of slots, and
       it has no case for a detached handle. But `latest(handle)` has no rate
       limit, so a device that calls it without a pause holds the loop up. A
       probe ran both at 1 kHz on 10 threads, twice a case, with two waiting
       and two polling devices. The figures are the loop's longest wait for a
       lock. Under the slots that is the lock that wakes the devices, which
       stays.

       | devices added | slots | lock | lock, retried without a yield |
       |---|---|---|---|
       | none | 8 µs | 8 µs | 5 µs |
       | four calling `latest(handle)` without a pause | 7 µs | 19.6 ms | 12.2 ms |
       | twelve tasks computing 10 ms at a time | 2 µs | 25 ms | 1.1 ms |

       No run tore or moved a snapshot. The probe is standalone, ran on
       macOS and aarch64 alone, and has no broken variant. It is
       `../20261217_pooled_snapshots/probes/duel.jl`, its output beside it.
     - Owed by the increment: the four sequentially consistent accesses in
       two small functions, the prototype's race probe as a test with its
       broken variant that must fail, and the rule that takes on one handle
       do not overlap.

   The lease and what follows from it, ruled on 2026-12-18:
   - **Each handle owns one snapshot.** `attach!` makes it. A take copies
     the newest publication into it and returns it, so a device's snapshot
     is written by that handle's take alone. The slot names a pooled
     snapshot only while the copy runs.
     - A snapshot kept past the next take is the same object as the new one,
       and whole. The mistake shows at every take.
     - The cost is one copy of the table a take, on the device's task. It is
       82 kB at 10 240 cells and is not measured for the take.
     - Rejected: a snapshot lent in place until the handle's next take, as
       the prototype has it. It copies nothing. But a snapshot kept too long
       is torn now and then with no error, a handle that is idle, crashed or
       detached pins a pooled snapshot, and the handle's reads need a
       refusal. The prototype's `:released_snapshot` reason is not built.
     - Rejected: a lease with an explicit end, a block around the read. It
       changes how every device loop is written, and the snapshot can still
       leave the block.
   - **One task at a time on a handle.** A take on one task overwrites what
     another task reads through the same handle. A device that reads on a
     second task hands it `copy(snapshot)`, a public method that allocates a
     snapshot nothing writes again. Rejected: a lock in the handle, which
     every read would pay for.
   - **`latest(sim)` returns a copy that nothing writes again.** The
     simulation keeps the last copy with its publication count and returns
     the same object until a new boundary is published. It costs one table
     allocated for each new boundary a caller sees, on the caller's task. A
     reader at a high rate attaches a device. Rejected: one snapshot that
     each call overwrites, which makes `a = latest(sim); step!(sim);
     b = latest(sim)` one object.
   - **`Snapshot` is one mutable type.** Its table and its build are
     `const`. Rejected: a mutable type inside and an immutable one outside,
     two types for one thing.
   - **A slot stays for the life of the simulation.** A detached handle's
     reads stay legal (D-244), and a task left behind by the join timeout
     may take during a later run. The cost is one atomic load a publication
     for each handle ever attached. Nothing stays pinned, since a slot is
     empty outside a copy. Rejected: the slot removed at `detach!`, which
     needs a handshake with a take in flight.
   - **The door fills the pool for its roster.** The pool holds one
     snapshot for each attached device, one for `latest(sim)`, one for
     `latest` and one spare. Publication then allocates nothing while the
     attached devices and `latest(sim)` are the only readers. The loop adds
     a snapshot only when a detached handle's take holds one more, and the
     pool never shrinks. With twenty devices the pool holds 23 tables, 1.9 MB
     at 10 240 cells, and the handles' own snapshots 20 more.
     - Rejected: three snapshots and growth alone, under which publication
       allocates inside a run.
     - Rejected: the worst case reserved, which counts every handle ever
       attached and so grows with the session.
   - **The binding rule.** The loop never writes a snapshot a reader holds.
     A device's snapshot is written by that device's own take alone, and one
     from `latest(sim)` or `copy` is never written. The glossary's gloss of
     a snapshot loses "immutable".

   Two more, ruled on 2026-12-18. Both stand unless the prototype finds
   against them:
   - **The loop reads the pooled snapshot in place.** Code on the loop's
     task never calls the public `latest(sim)`, which copies a table for
     each new boundary. `_stop_hit` reads at every publication with an
     honoured requester, and `_record` and `_report_join_timeout!` read once
     a run. The loop is the pool's one writer and reads between its own
     writes, so it needs no take.
   - **The simulation's take runs under a lock of its own.** `latest(sim)`
     and the simulation's `show`, which calls it, may each run beside a run
     (D-532), and so on two tasks at once. They share the simulation's kept
     copy, and its slot if it takes as a handle does. A second take that
     overwrites the slot lets the loop rewrite the snapshot the first is
     copying. The loop never takes this lock, so it still waits for no
     reader. The prototype reports the lock's cost.
     - Rejected: a rule that the calls D-532 lists do not overlap each
       other. It costs nothing in a run. But a monitor task beside a `show`
       at the REPL would tear a snapshot with no error.

   How the loop reaches a typed `Published`, and the handle's third type
   parameter, are answered ahead of step 2, under "Ahead of step 2" below.

   Scope and process, ruled on 2026-12-18:
   - *The prototype is fresh, and it is the implementation*
     (`../../rules/increment_rules.md`): one record and no brief.
     `d_combined.patch` no longer applies, with 31 errors from
     `git apply --check` at `ab9b0521`, and the rulings above replace its
     take, its lease check and its `latest(sim)`. Its worktree stays as a
     reference.
   - *The accepting figures.* Four pass or fail:
     1. The full gate and the examples' tests pass.
     2. A quiet publication allocates 0 B, with devices attached.
     3. No collection runs in any of the report's five configurations, with
        quiet devices and the log on.
     4. The race test passes, and its broken variant fails.

     The rest are reported and not gated: the take's cost at several table
     sizes, and the cost of first use.

   Left to the prototype, which reports on each:
   - Whether a take that finds no new publication skips the copy.
   - The take's cost at several table sizes, among the reported figures.

   Notes for building the increment, from the audit. Of the last two, the
   typed holder and the removal of `_record_received!` are done, by the
   table's type as a parameter. The slot takes the same parameter:
   - Two copy functions serve every holder of the table (section 3.4).
     `capture_table` makes fresh vectors, and a new `capture_table!`
     copies between two tables. It arrives here, with publication into a
     pooled record as its second caller. Before C its one caller would be
     the restore in `checkpoint.jl`, whose loop is one line now that
     `CellStore` is gone. That loop and the prototype's copier then go. The
     name calls a restore a capture. After the retirement every block is a
     bits type, so either copy is a plain memory move.
   - The source is `d_combined.patch` less A, and not `c_leased.patch`
     (section 3.7). C's own patch carries code that let the log hold a
     snapshot, which has no reader once B has landed.
   - The holder of the published snapshot and the hazard slot take the
     run's concrete snapshot type (section 3.3). The holder's field is
     abstract today, so a device's take-then-gather dispatches dynamically
     and allocates: 80 B and 61 ns a pass, against 0 B and 28 ns with the
     type known, by the audit's probe `device_gather_box.jl`. A handle's
     type then carries the model's table type. The compile cost of an
     attach is not measured, and the specialization pins in `test_build.jl`
     and the bound in `test_precompile.jl` are to be checked.
   - `_record_received!` in `src/devices.jl` goes with that change, noted on
     2026-12-18. The change now comes ahead of step 2, with the table's type
     as a parameter. `wait_next_snapshot` calls it to record the publication it
     received (§12.3). It is a function barrier, needed only while `latest`
     is abstract, where reading a snapshot's `counter` inline allocates 16 B
     a wait. With the type known, the raise of `last_seen` sits inline. The
     probes are `wait_alloc.jl` and `wait_repeat.jl` in
     `../20261217_pooled_snapshots/probes/`, the second with its outputs before
     and after the fix.
