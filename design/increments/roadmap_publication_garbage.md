# Roadmap: publication's garbage

The analysis `pending.md`'s bullet called for is done (§9.8, §10.7, §11.2,
D-269): `../reports/20261211_publication_garbage/report.md`, at `327a54d9`.
This file holds what follows from it: the plan, the rulings each step
needs, and what stays open. The findings and the figures live in the
report.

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
ahead of the code. Step 1 landed on 2026-12-16, and its record is
`20261214_run_log/notes_run_log.md`. By its decision 9 it was built from a
fresh prototype, since `b_flat_log.patch` no longer applied. Step 2's
protocol, its lease, its scope and its accepting figures are ruled. Its
prototype is fresh, with `d_combined.patch` in
`../reports/20261211_publication_garbage/patches/` as a reference, whose
take, lease check and `latest(sim)` the rulings replace. It was built on
2026-12-18 as D-540 and pushed on 2026-12-19, and its record is
`20261217_pooled_snapshots/notes_pooled_snapshots.md`. The prototypes'
worktrees under `../Redstone.jl-worktrees/publication_garbage/` were removed
once step 2 was pushed, and their diffs are that report's patches. The probes behind step 1's rulings of
2026-12-14 are committed in `20261214_run_log/probes/`, the folder step 1's
increment takes.

An audit of the signal machinery on 2026-12-12,
`../reports/20261212_signal_machinery/report.md`, proposes changes ahead of
both steps and inside each. They are entered below by its section numbers
as "the audit". Each is proposed. The work ahead of step 1 is ruled and
landed, and step 1's list says which of the rest are ruled.

The user ruled on 2026-12-14 that a signal is a bits type. The ruling and
its inventory are `../reports/20261214_bits_only_signals/report.md`. The
retirement is the first item of `../pending.md`'s work order, and it lands
before step 1 continues. The notes marked "the retirement" below say what
it changes here. In short:

- Every block of the signal table is then a bits type, so the log maps all
  of its cells. Decision 5's heap blocks and decision 8's second point go.
- A row's size is a sum of `sizeof` over its leaves (decision 6).
- The fresh prototype of decision 9 starts on the tree the retirement
  leaves.
- The status's storage of decision 8 keeps its heap share. A diagnostic
  record is not a signal, and its `Symbol`, `String` and `Any` fields stay.

The user ruled on 2026-12-14 that a run fixes its roster. `attach!` and
`detach!` are legal in `built` and `stopped` and refused in `initialized`
(D-522). The item landed on 2026-12-15, and its record is
`20261215_fixed_roster/notes_fixed_roster.md`. The notes marked "the roster ruling" below say what it
changes here. In short:

- A log has one roster. The door sizes the writers' storage and nothing
  widens it, so decision 8's third point goes.
- A row holds no roster index, and the log holds one list of writer names
  (decision 8).
- Every status that decision 7's reader returns has the same writers in
  the same order.

Ahead of step 1 came three commits. Each passed the full gate at 13 404
assertions, the count on the tip before them, and the examples' tests. The
user agreed to the list and its order on 2026-12-13. Two of the audit's
proposals moved out of it. The second copy function arrives with C, and the
log's name is ruled with B.

1. `CellStore` is removed, at `5b2e7e66`. The user approved the removal on
   2026-12-12. It was a one-field wrapper that nothing dispatched on, left
   from the kernel prototype (`a9f52a4c`), where the reads were its
   methods. Its `Vector` field kept a column view out of a signal table.
   The table now holds its arrays directly.
2. `Snapshot` has no scalar parameter (the audit, section 3.5), at
   `ec801e36`. A snapshot is built at one site, always with `Float64`.
   `Checkpoint` has no scalar parameter for the same reason.
3. The signal table's names take the spec's words (section 3.6), ruled on
   2026-12-13, at `a64b005d`. The glossary gives "store", "bundle" and
   "buffer" one meaning each, and the code used all three for the signal
   table in another. The mapping:
   - `Executor.store`, `Chunk.store`, `Snapshot.store` and the parameter
     `store` became `table`, as `ModelState.table` already was.
   - `StoreBundle` became `SignalTable`. Its field `stores` became
     `blocks`, §9.7's word for one element type's storage, and the
     generators' `buffer1` became `block1`.
   - `capture_stores` became `capture_table`.
   - `store.jl` and `test_store.jl` became `table.jl` and `test_table.jl`.
   - Every name in the glossary's sense stays, `sstores`, `StoreRead` and
     the diagnostics' `store::Symbol` among them.

   Rejected: no rename, and a rename of the fields and the type alone,
   which leaves two words for one thing. What the rename leaves:
   - The prototypes' patches no longer apply. `b_flat_log.patch` spells
     the old names on 29 lines and `d_combined.patch` on 55. B is mostly
     rewritten, so the cost falls on C, which is ported by hand.
   - The reports keep the old names. This file uses the new ones, except
     where it describes the prototypes' code.
   - `test_table.jl` also holds three testsets on discrete stores and one
     on the workspace, which its header calls contrasts. They are not
     moved.

Behind them, and no gate on step 1:

- `CheckpointMismatch`'s arm `what = :store` is `:layout`, agreed on
  2026-12-13: Appendix C at `78dbd6df`, the code at `c6732ceb`, under the same
  gate. The arm reports any item of the fingerprint apart from the
  root-input faces: a store's type, and also the cell-size list, a cell's
  address or type, the component-path list and the event list. `name`
  keeps its values. The check compares `ModelState.layout`, and the
  glossary calls the fingerprint "the structural layout". Rejected: no
  change, and a split of the arm by kind, which adds arms where `name`
  already tells the items apart. The `port.` prefix in `name` stays, as
  the deployment arm's `scope.` does. No log entry was written, the
  change being read as the spelling of a payload value.
- The spec no longer says "store layout" of the fingerprint, ruled on
  2026-12-13, at `9bc5582d`. Its four passages, §11.5, §12.7 twice and the
  glossary's entry, name the component-path list and the cell-size list,
  as Appendix C does. §11.5 gained one sentence on what the cell-size list
  holds. The diagnostic's message says "the structural layout" in its
  place, at `f7675bca`.

1. **B, the log.** The larger gain. It revises D-023's "log = retained
   snapshot references" and D-137's mechanism sketch (D-368). By decision 4
   it also splits the log in two and removes `logged`. Its decisions follow
   in the order they are taken. All nine are ruled. The second point of
   decision 8 is withdrawn by the retirement, and the third by the roster
   ruling.

   1. **The log copies.** Ruled on 2026-12-13. The log copies each retained
      boundary's cells, stamps and status into storage it owns, and it
      never holds a published snapshot.
      - Rejected: the references kept, with collections scheduled.
        Prototype A measured 7 to 12 full sweeps where the baseline had 3
        to 6.
      - Rejected: a pool of snapshot objects reserved at the door. The old
        objects remain, and a young pause grows with their count (report,
        section 3.2).
      - No reader may hold the log's storage. D-023 rejected preallocated
        rings for the proof of reader liveness they need, and a reader that
        held a row would need it again. By decision 4 both readers copy
        plain vectors out, so none holds one.
      - `Snapshot` gets no `==`, ruled the same day. No one definition
        serves. A run and its replay differ in the status, whose heartbeats
        and pacer record are wall-clock readings. Two simulations of one
        model hold two builds. A cell that holds `NaN` makes a table
        unequal to itself. Two runs are compared through `series`, as the
        tutorial compares them.
      - The ruling removes one candidate of a question pending in
        `RedstoneInspector.jl/design/initial_design.md`, the log-tail view
        as "a per-frame copy of the reference vector". No such vector
        exists.
   2. **The newest boundary.** Ruled on 2026-12-13. The log holds it. Every
      boundary is copied once into a row of the log's storage, retained or
      not, as the prototype does. A retained boundary keeps its row, and
      the row of one off the stride is reused at the next publication.
      - A read of the log then has one source and one address per cell,
        with or without a selection.
      - No boundary is copied twice, so a frame of one boundary gets no new
        worst case. The total grows: a boundary off the stride pays the
        copy, 2.4 to 5 µs at 10 240 cells for the whole table, and the
        selected ranges alone under a selection.
      - The report's figures include this copy. Its `log=small` rows
        reached a stride of 8.
      - The row serves both logs of decision 4. §11.2's promise that the
        run's final counters survive holds through it, and through
        `latest(sim).status` when the status log is off.
      - Rejected: the terminal boundary read from `latest` (the audit,
        section 3.2). It saves the copy off the stride. Every reader then
        joins two sources, a cell under a selection has two addresses, and
        the read rests on an invariant across the log and the plane: when
        the log has a first row, `latest` belongs to the same run.
      - Rejected: a copy when the loop stops, in the `finally` blocks of
        `_run_body!` and `step!`. It needs a flag for a row in use, and
        what an interrupt inside those blocks leaves was not checked.
   3. **The signal log.** Ruled on 2026-12-13, and its keyword on
      2026-12-14. `log_signals = true` logs every cell, `false` none, and a
      read set the cells it names. The selection lands in this increment.
      Publication does not change, and `latest` still carries the whole
      table. The selection is a view policy, as `log_max` is, and a replay
      under another selection recovers what a run did not log. `series`
      reads the signal log. Its parts:
      - *The spelling.* `log_signals` takes `true`, `false` or a read set,
        and the bare `log` is dropped. The ruling of 2026-12-13 gave these
        values to `log` itself. Decision 4 then split the status off, and
        `log = false` would have left the status log on. Rejected: a
        keyword for the selection beside a switch, since the two could
        contradict each other. A store selector is refused at the door, as
        `series` refuses it. The log does not need the set's labels, which
        serve `show` and a refusal's candidates.
      - *The storage.* One storage for the whole table and for a selection
        (the audit, section 3.1). Rejected: the prototype's second kind of
        rows.
        - The log keeps, per leaf eltype, the ranges of the live block it
          copies. The whole table is one range. A boundary's write is one
          `copyto!` per range. `series` resolves a read against the build
          as today and translates its address into the log's narrower
          table.
        - The prototype's selection compiles at the door for each new set
          of labels: 123 ms the first time, and 53 ms for the same cell
          under a new label. The log's type now depends on the model's leaf
          eltypes alone.
        - The audit's probe `subtable_log.jl` ran this storage on ports of
          mixed leaves, for the whole table and for a selection.
        - The selection is then no longer built from the prototype's patch.
      - *What `series` answers.* The cell is the unit. A selection logs the
        whole cell of each of its entries. `series` answers any read whose
        cell is logged, at any leaf and under any label, and refuses the
        rest in one throw. The prototype refuses a leaf of a logged port.
        Rejected: logging the selected leaf alone, which makes what is
        logged finer than the table's addresses.
      - *The refusals.* Ruled on 2026-12-14. `series` refuses a read whose
        cell is not logged as `ReadResolution` with the reason
        `:not_logged`, every miss collected and the logged labels as
        candidates. Under `log_signals = false` it is refused as
        `ArgumentInvalid(call = :series, reason = :disabled)`, as
        `trace(sim)` is under `trace = false`. Rejected: the empty columns
        that `series` returns today under `log = false`, which hide the
        cause.
      - *Owed.* The cost of a boundary's copy under a selection of a few
        hundred scattered cells. The fresh prototype measures it before the
        record is written.
   4. **The status log.** Ruled on 2026-12-14. A snapshot, the logged
      signals and the status are three things. A snapshot serves devices
      through `latest`. It is whole, it is built at every boundary, and the
      log neither holds one nor rebuilds one. The signals and the status
      are logged apart, each with its switch and its reader.
      - *The switch.* `log_status` takes `true` or `false` on the four
        doors. Its default is `true`, since the status history is kept
        today whenever the log is on.
      - *One retention policy.* `log_every`, `log_max`, the thinning and
        decision 2's newest row yield one row number per boundary. Each log
        that is on writes its own arrays at that number, beside the stamps.
        Row `i` of one log is the boundary of row `i` of the other. With
        both off, no row is claimed. Rejected: a stride and a bound of its
        own for the status.
      - *The reader.* The status log has a reader of its own. It returns a
        plain value built on call, as `series` does: the stamps, and one
        `FrameworkStatus` per retained boundary. Under `log_status = false`
        it is refused as `ArgumentInvalid` with the reason `:disabled`. Its
        name and its fields are in decision 7. It costs about 50 MB
        on a full default log, estimated from the record's size and not
        measured.
      - *`logged` is removed.* It was ruled on 2026-12-13 to stay, and on
        2026-12-14 to return a stamped view, a value that behaves as a
        vector, copies one boundary per access and refuses once its run has
        moved. Both rulings are withdrawn. A row of a selected log cannot
        be rebuilt into a whole snapshot, so the status had no reader
        there. Rejected:
        - `logged` refused under a selection, with stamps and cells alone
          in a selected log, as the prototype has it. A selection must not
          give up the run's record of diagnostics.
        - A snapshot over narrow blocks under a selection, each block
          answering the logged indices alone. It adds a second kind of
          block, and an element type that differs by mode.
        - The status as a field of `Series`, which every `series` call
          would build.
        - A vector of copies, as the prototype built it. It holds the log's
          memory a second time, 1.9 GB for 20 001 rows at 10 240 cells.
      - *What is lost.* A past boundary as one whole value. A past cell is
        read through `series` when it was logged, and by replay when it was
        not, as §11.2 already answers for the state.
      - *The tests.* They call `logged` 133 times. The calls move to
        `series`, to the status reader, and to a helper that builds a read
        set of every cell for the comparisons of whole tables.
   5. **The memory policy.** Ruled on 2026-12-14. The log's storage of bits
      types is memory-mapped, outside the collector's accounting.
      Amended on 2026-12-16, with the reasons in
      `20261214_run_log/notes_run_log.md`. A door unmaps no log, and the
      collector alone does. After its install a door collects when the logs
      have mapped a sixteenth of memory beyond what the last such collection
      left. This replaces the release and the collection at half of memory
      below.
      - Under a finite bound it is reserved whole at the door, and under
        `log_max = Inf` page by page, one mapping inside the loop each time
        a page fills. The prototype measures that mapping.
      - A row is committed at its first write. The report's `log=on` rows
        for B + C wrote 20 000 fresh rows a run, and the worst frame of
        three runs was 77 µs late.
      - A door reserves the new log's storage after its checks and before
        its first write, installs the new run, and then releases the last
        run's storage. Ruled on 2026-12-15, in place of a release before the
        reservation. The collector feels no pressure from memory it does not
        count, so it might never free the old log. The door unmaps the old
        pages and empties the old log's list of them, so that no array over
        unmapped memory stays reachable.
        - A reservation that fails is then one more refusal, with nothing
          written and the old run intact. Released first, the old run stays
          installed with an emptied log. From `stopped` the finished run's
          log is lost. From `initialized` the next boundary publishes into a
          log with no pages. A Ctrl-C between the two steps leaves the same.
        - The cost is that the two reservations are held at once. Where the
          system counts them together, a log above about half the limit
          opens once and the next door is refused. A door with the log off
          releases it. The new rows are not touched before boundary zero,
          after the release, so physical memory does not double.
        - On the development machine, 16 GB under macOS, seven mappings of
          1070 GB in all were held at once. Windows commits a mapping's
          whole size when it is made, by a reading of `Mmap`'s source. Linux
          checks each mapping alone by default, and their sum under strict
          overcommit or `ulimit -v`. Neither was run.
        - Rejected: on a failure, a release of the old log and a second try.
          It loses the old log when the request is simply too large.
      - A door collects when the logs not yet released pass one half of
        memory. Ruled on 2026-12-16, with its reason and figures in
        `20261214_run_log/notes_run_log.md`.
      - Blocks of a reference eltype stay heap arrays, which `Mmap.mmap`
        refuses and the collector must trace. Every mapped row type is
        `isbitstype`.
        - The retirement removes the first sentence. No block of cells
          has a reference eltype then, and every one is mapped. The
          status's heap table of decision 8 is the log's only heap share.
      - Rejected: the reservation inside Julia's accounting, as the
        prototype built it. The log's size then sets the collector's
        rhythm, by the figures below.
      - Rejected: every row written at the door. No frame then pays a first
        touch, which agent B measured at up to 6.2 ms in one row of 2000
        (`../reports/20261211_publication_garbage/prototypes/b_flat_log.md`,
        section 4), and a run that cannot fit fails before it starts. The
        run holds its full memory from the first frame, 5.4 GB at this
        size, and the door takes about a second. It is taken up again if
        the Linux measurement asks for it.
      - Rejected: pages pinned with `mlock`. Privilege limits it, and it is
        a property of the process, as a scheduling class is. It belongs in
        a deployment note.
      - Rejected: commit in pieces under a finite bound, which buys nothing
        once a reservation costs addresses alone.

      The hazard that remains: a reservation takes addresses and no memory.
      If memory runs short mid-run, a row's write stalls the loop or the
      system kills the process, with no exception for Julia to catch.
      Decision 6 answers it.

      Measured on 2026-12-14, on the combined prototype with the GUI
      stand-in and the churn device at 80% load. The outputs and the probe,
      `acct.jl`, are in `20261214_run_log/probes/`.
      - A reservation inside Julia's accounting sets the collector's
        rhythm. At the default bound, 5.4 GB, no collection ran in three
        runs of 20 s. One run of 120 s had 11, the median pause 0.79 ms and
        the longest 3.26 ms. The report's rows for the same devices have 18
        collections in 20 s and a longest pause of 0.70 ms under
        `log=small`, and 103 and 0.40 ms with the log off.
      - An array from `Mmap.mmap` adds nothing to `Base.gc_live_bytes()`,
        where a plain array of 800 MB adds all of it. It is an ordinary
        `Matrix`, filled with zeros. Corrected on 2026-12-16: `finalize` on
        the array, timed here at 18 µs, unmaps nothing. `Mmap` attaches its
        finalizer to the array's `Memory`, which the release has to finalize.
        `Mmap.mmap` refuses a reference eltype.
      - `Mmap.mmap` also refuses a struct with a field of type
        `Union{Nothing,Float64}`. The struct is free of pointers and is not
        `isbitstype`. A writer's row of totals, suppressed counts, a
        `Float64` heartbeat and a `UInt8` task state is 240 bytes and maps.
        Without the suppressed counts it is the prototype's 128 bytes
        (decision 8).
   6. **The door's advisory.** Ruled on 2026-12-14. A door warns of a large
      log, and the simulation's `show` prints the log's memory. The default
      bound stays the fixed 65 536. Nothing is built.
      - *The ceiling.* Under B a row's size is exact at the door
        (`_row_bytes` in the patch), the heap blocks of decision 5
        included. Under decision 5 the reservation costs nothing there. It
        is a ceiling of `log_max + 2` rows, which a run reaches when the
        log first fills. Thinning reuses rows from then on.
        - After the retirement a row has no heap share, and its size is a
          sum of `sizeof` over its leaves. The prototype's `_cell_bytes`
          counts one pointer for any type that is not a bits type. That
          undercounted a handle, which Julia stores inline at its own
          size, 16 bytes for the suite's terrain fixture. The arm goes.
      - *The advisory.* A door reports a new diagnostic kind when the
        ceiling passes one half of `Sys.total_memory()`. It is a warning
        with a bits payload, the reserved bytes and the total. The door
        reports it once into the loop's cell, as `run!` reports
        `ThreadBudget` (D-027), and the first frame top drains it. Its
        message names the figure and the three ways out: a smaller
        `log_max`, a selection, and `log_signals = false`. Under
        `log_max = Inf` there is no ceiling and the door is silent. The
        kind's name is in decision 7.
      - *The `show` line.* The log's line gives the bytes written and the
        bytes reserved, whatever their size. Written is a high-water mark,
        since a row that thinning frees stays committed.
      - *The spec.* §11.2's bound stays "a count, not a memory budget". Its
        reason goes, since it rests on a snapshot's bytes being fuzzy
        (D-137, D-368), which no longer holds for the log. The count
        converts to memory through the row's size, which `show` prints,
        and no longer through `Base.summarysize` of a snapshot.
      - *What the kind costs.* Appendix C's set gains a fifteenth kind and
        `KindCounts` a fifteenth `Int`. A writer's row of decision 8 is
        then 136 bytes where the prototype's is 128. The inspector's
        source names no kind and reads no counter, by a grep on
        2026-12-14.
      - Rejected: `Sys.free_memory()` as the measure. It read 0.83 GB of
        16 GB on the development machine on 2026-12-14, since macOS counts
        its file cache as used, and it changes from run to run.
      - Rejected: a fixed figure, which is wrong on a small machine and on
        a large one.
      - Rejected: one quarter as the fraction. The default bound at 10 240
        cells, 5.4 GB, would warn on a 16 GB machine, where decision 5's
        runs fit.
      - Rejected: a refusal when the reservation exceeds total memory.
        Under decision 5 such a run is legal, and a short one succeeds: 10 s
        at 1 kHz writes 10 000 rows of 65 538. It also goes past "a warning
        and a sizing rule, never a hard error". It is taken up again with
        "every row written at the door".
      - Rejected: a default bound derived from a byte budget, which reopens
        D-137 and D-368. A count gives a coverage in time, and a byte
        budget changes the retained density when a model gains a cell.
   7. **The log's words.** Ruled on 2026-12-14. The keywords `log_signals`
      and `log_status` are ruled under decisions 3 and 4.
      - *The spec's word.* "Log" stays the one term, with two named parts,
        the signal log and the status log. The glossary defines the log
        today as "the retained sequence of published snapshots (the same
        objects, no copies)", which decision 1 makes false. The docs commit
        starts from this draft of the entry:

        > **log** — the run's record of its retained boundaries, in storage
        > it owns: for each, its stamps, the values of the logged cells (the
        > signal log) and the framework status (the status log).
        > `log_signals` and `log_status` switch the parts. `log_every` and
        > `log_max` choose the boundaries, for both. It holds no snapshot.
        > It is derived data, recomputable from the trace by replay.

        The inline gloss at the spec's six uses becomes "(the retained
        record of published boundaries)". The unit is a "retained boundary"
        in the spec and never a "row", since the code stores it as a
        column. §11.2 defines the stamps in one sentence: `t`, `frame` and
        `boundary`.
      - *The status reader.* `status_series(sim)` returns a `StatusSeries`
        of four fields: `t`, `frame` and `boundary`, and `status`, one
        `FrameworkStatus` per retained boundary. The three stamps are
        `Series`'s own, under the same names. With both logs on,
        `series(sim, r).boundary == status_series(sim).boundary`, which a
        test pins. The reader is refused as `ServiceLifecycle` while
        running, as `series` is, and as
        `ArgumentInvalid(call = :status_series, reason = :disabled)` under
        `log_status = false`. Rejected: `status_log(sim)`, which reads as
        the keyword `log_status` reversed and gives "status log" to both
        the storage and the copy handed out.
      - *The type.* `SnapshotLog` becomes `RunLog`. A `Run` owns it, and
        its life is the run's, from one door to the next. Rejected:
        `BoundaryLog`, which names what any log here retains, and a bare
        `Log`. The increment writes the name with the renaming of rows to
        columns, which rewrites the same lines (the audit, section 3.6).
      - *The kind.* Decision 6's kind is `LogMemory`, with `reserved::Int`
        and `total::Int` in bytes, and `log_memory` in `KindCounts`.
        Rejected: `LogBudget`, since §11.2 says the bound is not a memory
        budget.
   8. **Three build points that touch the contract.** The first is ruled,
      the second is withdrawn by the retirement, and the third by the
      roster ruling.
      None is in the report's list of rulings.
      The first two are in the prototype's notes, sections 6 and 7.
      - The status's storage. Ruled on 2026-12-14, the prototype's shape on
        mapped arrays. `FrameworkStatus` keeps its shape. The log stores a
        projection of one, and decision 4's reader rebuilds it on call.
        - The numbers are mapped, as the cells are. One row per boundary
          holds the pacer's record, 64 bytes, and the index of a list of
          writer names. One row per writer and boundary holds the totals, a
          `Float64` heartbeat and a `UInt8` task state, 136 bytes with
          decision 6's kind.
          - The roster ruling removes the index. The row holds the pacer's
            record alone.
        - The writers' names are one list of strings per roster, on the
          heap. A roster changes between runs alone.
          - The roster ruling makes it one list per log, set at the door.
            A writer's place in a row is then its identity for the whole
            run.
        - The diagnostic values stay on the heap, in a table keyed by row.
          A row whose drain took one keeps its `recent` rings and its
          `suppressed` counts there, until thinning drops the row. A quiet
          run holds no heap object for the status.
        - `suppressed` sits beside `recent`. `report_cell!` counts an
          occurrence as suppressed only when the ring is full, so a row
          with a count has a ring, and its heap entry exists already. In
          the row the counts would take 120 bytes per writer and boundary
          and be zero on every quiet row. `totals` counts the suppressed
          occurrences too.
        - The log shares the `recent` rings with the snapshots that
          published them, which decision 1's "storage it owns" excepts. A
          drained ring is never written again (D-369), and a copy would
          allocate once more per noisy row. C must therefore never reuse a
          `recent` vector in a pooled snapshot. The status reader returns
          the shared vectors. Decision 1's rule that no reader holds the
          log's storage guards mapped rows against a door's unmapping, and
          the collector keeps a heap vector alive.
        - A noisy boundary off the stride loses its `recent` when the
          newest row is rewritten, as its snapshot dies unretained today.
          `totals` still counts it.

        What was found on 2026-12-14:
        - The diagnostic values cannot be mapped. Twelve of the fourteen
          kinds carry a reference. Five of them carry a value of type
          `Any`, the user's value or an exception, and seven a `String`, a
          `Symbol` or a vector of them. `DebtReanchor` and `ThreadBudget`
          alone are bits types. The check is `status_rows_mmap.jl`, beside
          decision 5's outputs.
        - The collector's work follows the number of diagnostics and not
          the run's length. A run that reports at every frame retains
          records at every retained row, and `log_status = false` is its
          way out, by decision 4.
        - `totals` is cumulative, so the difference of two rows counts each
          kind between them, from the mapped numbers alone. Only `recent`
          holds a record's content.
        - What a retained table costs, by `status_retention_gc.jl` beside
          decision 5's outputs. With 65 538 noisy rows of one `StepFloor`
          each, 38 MB, the median young pause goes from 0.08 to 0.10 ms and
          the median full pause from 8.2 to 16.8 ms. With 16
          `OutOfClaimEntry` a row they are 0.13 and 29.3 ms.
        - What retention does to the collector's rhythm, by
          `status_promotion_gc.jl`. It reports one `StepFloor` per boundary
          through a real cell and account, unpaced, under §11.2's doubling
          stride. Over 1 000 000 boundaries the ring retained gives 6
          collections, 2 of them full, and 55 to 60 ms of pause in all.
          The ring dropped gives 7, none full, and 3 ms. Over 4 000 000
          they are 9, 3 full and 99 to 115 ms against 29, none and 11 ms.
          The first fill alone costs one collection of 4.9 ms. Promotion
          fades as the stride doubles. A paced figure is owed from the
          fresh prototype.

        Rejected:
        - Each record rendered to text in a mapped buffer. The loop would
          format strings on a noisy frame, and the reader would get text
          for a typed record.
        - The counters alone, which drop the records' content against
          decision 4.
        - `FrameworkStatus` as a bits type. A tuple of writers needs the
          roster's size as a type parameter, which changes between runs and
          would reach `Snapshot`'s type. A static vector of `DiagValue`
          holds pointers, since a `Union` is stored inline only when every
          member is a bits type.
        - A bits form of the seven kinds that hold names. It needs a second
          form of each and a mapped store of variable length with a free
          list under thinning, and the five kinds that hold `Any` stay on
          the heap.
        - A cap on the content the log keeps, the first 25 occurrences of a
          kind per writer. `log_max` already bounds the heap share and the
          doubling stride already makes promotion fade. The cap would only
          shorten the pauses of a run that reports at every boundary, which
          `log_status = false` covers, and it loses content.
        - A leaner heap entry than the prototype's, which holds one tuple
          with a `KindCounts` per writer on a noisy row, 586 bytes a row.
          A pause follows the count of live objects and not their bytes
          (report, section 3.2). An entry for the noisy writers alone saves
          bytes and at most two objects in five.

        The point meets "Diagnostic records" under "Open after both".
      - Reference-typed cells. Withdrawn on 2026-12-14 by the retirement.
        No cell holds a reference, so the log copies none. The prototype
        copies such a cell as a reference into pages that a full
        collection marks. What was found before the ruling, by
        `reference_pages_gc.jl` in the retirement report's `probes/`:
        - A handle over data frozen at build costs little. With 10 handle
          cells over 65 538 rows a young pause stays at 0.08 ms and a full
          pause goes from 7.4 to 7.8 ms. With 1000 cells the pages are
          500 MB of counted heap and a full pause is 40 ms.
        - A reference rebuilt at each boundary makes the collector rescan
          the whole block at every young collection, since the write
          stores a young reference into an old array. With 10 cells in
          one block a young pause is 1.37 ms. In pages of 512 rows it is
          0.11 ms.
        - Every retained boundary keeps its own copy of what a rebuilt
          reference points at, and the door's advisory does not see it.

        These findings are among the retirement's reasons.
      - The writers' matrices. Withdrawn on 2026-12-14 by the roster
        ruling. A log has one roster, so the door sizes the writers'
        storage and nothing widens it. The prototype widens inside the
        loop when a device attached after the door makes the roster
        outgrow the matrices, at one copy of every page's matrix. What was
        found before the ruling:
        - `run!` is not a door. A log lives from one door to the next, and
          before the ruling the roster could change between two advances
          of one run, as in `init!`, `step!`, `attach!`, `step!`. It never
          changes inside a loop (§11.3).
        - The trace grows its schema list at each roster change, in
          `_install_writers!`. The log would have widened at the same
          site, with a roster index in every row.
        - A row before the change keeps its narrower roster, and the
          reader stops at that roster's length. A writer's place in a row
          then differs from one roster to the next, and the statuses of
          one run differ in width.

        These findings are among the roster ruling's reasons.
   9. **Scope and process.** Ruled on 2026-12-14.
      - *One increment, two commits.* The selection is inside it, by
        decision 3, and is no stage of its own. Under the audit's storage the whole table is
        the one-range case of a selection. A whole-table stage would build
        `log_signals::Bool`, and the next would touch the same doors and
        docstrings again.
      - *The prototype is the implementation*
        (`../rules/increment_rules.md`): one record, no brief, two patches.
        `b_flat_log.patch` no longer applies, and the matrix pages and the
        audit's storage rewrite most of it, so the prototype is fresh. It
        appends its notes at each point.
      - *The build order.* Ruled on 2026-12-15, in place of the storage
        first. The prototype is one, and it lands as two commits, each with
        the full gate green.
        1. The readers, over today's log of snapshots. `status_series`
           arrives, `logged` goes, and the tests move. The `log` keyword and
           what `series` answers under `log = false` do not change.
        2. The storage with `series`, the two keywords and their refusals,
           then the status log, then the kind and the `show` line, then the
           measurements.

        The suite calls `logged` 168 times in 14 files, and many of the
        calls compare a replay or a restore bit for bit. The moved tests
        pass first over a log already trusted, and then judge the new
        storage with few changes. The cost is a few lines of
        `status_series` and `series` written twice, and a spec one commit
        ahead of the code. Rejected: a multi-stage increment, whose brief
        and fresh agents would rebuild a prototype that works.
      - *The start.* The prototype starts once the retirement and the
        roster item have landed. The comment sweep rewrites comments in
        every `src/` file and would conflict with a prototype in flight.
        It was first ruled to come before the prototype. Later the same
        day the user put it after this item in `../pending.md`'s work
        order, so the prototype meets no swept file. The tree it starts
        from has no storage for reference cells, no selection over them,
        and one roster per run.
      - *The docs.* One docs commit after the readings round, ahead of the
        patch. The owed measurements can still move sentences in §11.2 and
        §9.8, and until then this file holds the rulings.
      - *The inspector.* Its source and tests call neither `logged` nor
        the log's keywords, by a grep on 2026-12-14. One tutorial page,
        `docs/src/tutorial/approach.md`, and one example test,
        `examples/test/test_longitudinal.jl`, name them.
      - *The accepting figures.* They come from the report's harness at
        10 240 cells and 1 kHz, against the baseline and the log-off row
        of the same tree. Four pass or fail:
        1. The full gate and the examples' tests pass.
        2. No full collection runs in any of the five configurations.
        3. The log allocates nothing in the loop under a finite bound,
           measured through `phase_bodies`.
        4. With the log on, the collection count and the live heap match
           the log-off row. This tests decision 5. The prototype's counted
           reservation gave 1 to 4 collections and 5.2 GB under `log=on`.
           The prototyper proposes the tolerance from three repeats, since
           the count's spread from run to run is not known.

        The rest are reported and not gated:
        - Lateness, which young pauses set until C lands.
        - A boundary's copy under a few hundred scattered cells
          (decision 3).
        - The mapping inside the loop under `log_max = Inf` (decision 5).
        - The paced promotion figure (decision 8).
        - The status reader's cost on a full default log (decision 4).
        - The compile cost of a new selection at a door (decision 3).

   Notes for building the increment, from 2026-12-12:
   - The cells' pages become one `Matrix{T}` per leaf eltype, cells ×
     boundaries, in place of the prototype's flat vector with hand-written
     offsets. A boundary's leaves are then a column and a leaf's history a
     row. Every array in the log has the slot as its last index, as the
     writers' matrix already does. `series` reads in place through a
     `SignalTable` of column views at the cell's own address, which retires
     `_row_addr`.
   - A check read one `Float64` cell through the real `gather_cell` from a
     matrix of 10 240 × 2000, at a shifted address in a flat vector and
     through a column view held in a sibling wrapper. The two agreed in
     value and in allocation. They took 5.2 and 5.7 µs for 2000 reads, and
     6.0 and 3.9 ms for the first call, compilation included. The read is
     inlined into its caller, so neither form reuses a compiled body. The
     script is `../reports/20261212_signal_machinery/probes/matrix_pages.jl`.
     It ran neither the view read without `CellStore` nor a port of mixed
     leaves. The audit's `subtable_log.jl` has since run both.
   - The names follow the layout. The prototype calls a boundary's data a
     row (`TableRows`, `rows_per_page`, `_write_row!`) and stores it as a
     column. This file and the report say "rows" in the prototype's sense.
   - Two smaller points from the audit (section 3.7). One page struct holds
     the four arrays the prototype indexes in parallel. The audit also
     kept the heartbeat a `Union{Nothing,Float64}`. Decision 5 overrides
     that: a mapped row must be `isbitstype`, so the heartbeat is a
     `Float64` with `NaN` for none, as the prototype has it.
   - B needs no second copy function. Under the audit's section 3.1 the
     log's write is its own loop over ranges, and by decision 4 no snapshot
     is rebuilt from a row.
   - After the retirement the table could be one byte buffer, each cell
     loaded whole, and a log row one byte range. Step 1 does not take it
     up and keeps one matrix per leaf eltype. The retirement report's
     section 8 has the case for and against, with a probe.

   Notes for the prototyper's prompt, from 2026-12-14. None is a gap in
   the rulings. Each is a point the prototype reads and reports:
   - `Mmap` becomes a dependency. It is a standard library, and
     `Project.toml` does not list it today. Nothing was checked on Linux or
     on Windows.
   - A trim commit builds a log too. The glossary says the four doors and
     a trim commit build the recorders anew. Every one of them goes through
     `_open_run!`, so the release of the last run's storage has one site.
     Decision 5 speaks of doors alone.
   - A reservation the system refuses. Decision 6 calls a reservation above
     total memory legal. Linux by default refuses one mapping larger than
     memory and swap together unless it is made with `MAP_NORESERVE`, which
     `Mmap` does not pass. That is from knowledge of the kernel and was not
     run. The prototype proposes what the door throws and what its message
     names, for the readings round.
   - The placeholder run. A new `Simulation` holds a log before any door,
     and that log reserves nothing.
   - Pages under a finite bound. Decision 5 reserves the storage whole at
     the door, and the notes above speak of pages. Whether a finite log is
     one page is the build's to settle.
   - The docs and the examples. `docs/src/tutorial/approach.md` and
     `examples/test/test_longitudinal.jl` use `logged` or the old keywords,
     and the increment carries them.
   - The harness. The report's `harness/` passes `log=on` and
     `init:log=…`. It takes `log_signals` before decision 9's accepting
     figures are run on the new tree.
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
       `20261217_pooled_snapshots/probes/duel.jl`, its output beside it.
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
     (`../rules/increment_rules.md`): one record and no brief.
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
     `20261217_pooled_snapshots/probes/`, the second with its outputs before
     and after the fix.
3. **Whatever is ruled on B and C**, two spec corrections from prototype A,
   which is not landed. Both landed on 2026-12-19 as D-542, which also
   records why the schedule and the gate lost:
   - §9.8's sentence that a scheduled `GC.gc(false)` moves collection out
     of the critical path does not hold at this tolerance. §9.8 now rules
     that the framework schedules no collection and never switches the
     collector off.
   - The collector's switch is per thread, so a gate around a frame needs a
     pinned task, against §12.2's "no sticky tasks" (D-027). §12.2 now says
     so. Its sentence also read "there are no sticky tasks", which is false
     of a `run!` called on the root task. It now says that the framework
     spawns none.
   - The user ruled the same day that §9.8's sentence on arena allocation in
     the style of Bumper.jl does not belong in the spec. It is removed, and
     D-542's Rationale records it.

## Ahead of step 2: the table's type as a parameter

The user ruled on 2026-12-18 that the signal table's concrete type surfaces
as a type parameter through the hierarchy, with `Simulation` as the bridge
between the model's side and the periphery's. It landed on 2026-12-18, ahead
of step 2. The shape below was the proposal.
The prototype settled it on 2026-12-18 as D-537, and its record is
`20261218_table_type/notes_table_type.md`. Two points differ from the
proposal, both the coordinator's rulings for the user's review. The parameter
is spelled `ST`, on `Snapshot` too. The inner constructor reads the table's
type off the model and checks nothing, so a mismatched pair cannot be built.

The question came from step 2's pool. `DataPlane` has no type parameter, so
the loop cannot reach a `Published` of a known table type through it.

- Rejected: an assertion in one helper,
  `sim.data_plane.publication::Publication{typeof(sim.model.exec.table)}`.
  It is the smallest change. But it checks at every read that an object of
  the plane agrees with an object of the model, which the constructor alone
  makes true. The pool's shape is the model's, its life is the
  simulation's, and its home is a plane that knows no type of the model.
- Rejected: the typed publication carried by `LoopHooks`. It recovers the
  type by the same assertion once an advance, and `latest(sim)` and
  `attach!` need it outside the loop.

The periphery holds things shaped by the model in four places today, and
each recovers the type its own way:

| what | how it is held | how the type comes back |
|---|---|---|
| the run's log | `Run.log`, abstract | a dynamic call to `log!` |
| a device's drain | `RosterEntry.drain::Function` | a compiled closure |
| a roster's handle | `RosterEntry.handle::Any` | an assertion in `_handle` |
| the latest snapshot | `Published.latest`, abstract | an assertion in `_stop_hit`, and none for a device |

`Simulation` took its model's type as a parameter with D-534. Before it no
part of a simulation could know the model's types.

The proposed shape:

- `Simulation{M<:Model{Float64}, S<:SignalTable}`, the model's type first.
  The user's reading of 2026-12-18 is that a simulation is qualified first
  by the model it simulates, and `Simulation{X}` keeps the meaning D-534 gave
  it. `S` repeats what `M` holds inside, as the length does in
  `SMatrix{3, 3, Float64, 9}`. The inner constructor checks once that `S` is
  the type of the model's table, and no other code builds a `Simulation`.
  - Rejected: `Simulation{S, M<:Model{Float64,<:Executor{Float64,S}}}`, where
    the bound makes the compiler refuse a mismatched pair. The bound can only
    name a parameter that stands before it, so the table's type would come
    first. A probe with stand-in types,
    `20261217_pooled_snapshots/probes/bridge_bound.jl`, shows that Julia
    1.13.5 accepts the form, with concrete fields and a `latest` that
    infers. It was not tried on the real types or on the Julia floor.
  - `Simulation{M}` is then an abstract type, as `SMatrix{N, M, T}` is. A
    field or a container declared so boxes. None is today, and
    `../rules/code_rules.md` takes a line on it when the item lands.
- `Published{S}`, `DataPlane{S}` and `DeviceHandle{B,G,S}` carry it. Step 2
  adds the pool and the slots to the plane under the same parameter.
- The roster stays as it is. Its handles differ by binding and read set, and
  the loop reads no handle's snapshot.
- The run's log stays behind its dynamic call, which allocates nothing.
  `RunLog{C,R}` follows from the table's type alone: `C` is the table's
  `NamedTuple` with a `Matrix{L}` for each `Vector{L}`, and `R` has the same
  keys with one value type. No field declaration can state that, so the
  log's type could surface only as a third parameter that the constructor
  alone ties to `S`. The retirement report's section 8, the table as one
  byte buffer, would leave the log no parameter at all.

What it removes: the assertion in `_stop_hit`, `_record_received!`, the
80 B of a device's gather that the audit measured, and the assertion step 2
would have added.

The prototype measured what was open here: the compile cost, the bound in
`test_precompile.jl`, the pins in `test_build.jl` and a device's gather on the
typed tree. The figures are in the record. The first run of a table type
costs 24 ms more, and nothing else grew.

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

## The trace's kept records

The storage, the five points a prototype needed first, and the step's scope,
process and accepting figures are ruled, all on 2026-12-20. The increment's
folder is `20261220_trace_storage/`. The fault and its figures are in
sections 5.1 and 5.6 of
`../reports/20261219_lateness_quiet/report.md`. Every figure below is
estimated from sizes that report measured, and none is timed.

- **The trace's storage is a sparse byte stream on mapped pages.** Ruled on
  2026-12-20. The run owns the storage. The drain writes each drained
  batch into it as bytes: the frame, the writer's index, and each touched
  position with its value. The pages are mapped outside the collector's
  count through the log's `_mapped`, under the log's count and its door
  collection (D-530). A record allocates nothing.
  - Every value is a bits type (D-518), since staging converts it to the
    root input's declared type. The heap shape of today's record comes from
    its container, a vector of pairs that box each value. A value's type
    follows from its position in its writer's schema, and the door fixes
    the writers (D-524).
  - The trace has no bound (D-029), so the door knows no size. The
    storage is mapped page by page inside the loop, as the log does under
    `log_max = Inf`.
  - Variable length costs an append cursor alone. The trace never drops a
    record, each is written once at the tail, and replay reads them in the
    order written. The storage needs no free list and no index. Mapped
    storage for diagnostic records would have needed a free list under the
    log's thinning (step 1, decision 8).
  - A record does not span pages.
  - Four `Float64` inputs make a record of 64 B under the layout below,
    where the heap record is 611 B and 14 objects.
  - Rejected: a dense typed column for each writer. A `Batch` is a bits
    type and maps with no encoding. Its size follows the surface's width,
    2.7 kB a drained batch for a greedy claim of 300 `Float64` faces,
    which D-176 exists to prevent.
  - Rejected: an index column and one value column for each leaf eltype,
    as the table and the log have. It needs no pointer. But several page
    lists grow at different rates, and a value's leaves are spread over
    them.
  - Rejected: plain pages of bytes on the heap. They remove the count of
    objects, which is the measured cause, and the trace is small beside
    the log. But a page allocated in the loop is counted and can start a
    collection inside the frame's work, and it is a second mechanism
    beside `_mapped`.
  - The log keeps its matrices. Its data is rectangular, with one eltype a
    matrix, and `series` reads a slot through the table's own gather. The
    log and the trace share the mapping layer and nothing above it. The table as
    one byte buffer stays the open door of
    `../reports/20261214_bits_only_signals/report.md`, section 8, and the
    log would follow the table there.
- **`Trace` stays the value it is.** Agreed on 2026-12-20. It holds its
  records on the heap in D-176's format, and `trace(sim)` decodes the
  storage into one. D-176 already places the one record format "at the trace's
  edge".
  - The cost moves from the loop to the reader who asks. Four inputs staged
    at 1 kHz for an hour decode into about 2.2 GB and up to 50 million
    objects, against 230 MB in the storage. A second call builds a second
    copy, where today's call copies pointers.
  - A full collection marks every object of a decoded trace. A paced run
    that starts while a long one is alive may meet full pauses on the order
    of a second, by a scaling of step 1's decision 8 figures.
  - The spec and the docstring do not promise that the returned `batches`
    can be appended to. A read-only vector can then replace the `Vector`
    without a break.
  - Deferred to "Log and trace persistence" in `../pending.md`: a `Trace`
    that holds the packed bytes and decodes on access, and a replay feed
    that reads them packed. `replay!` builds a record and a closure for
    every batch today, whatever `Trace` holds, so the feed is the larger
    saving. That bullet gains the question when this step's docs land:
    what a loaded trace is in memory, and whether replay reads it packed.

- **The record's layout.** Ruled on 2026-12-20. A record is a header of
  16 B and one entry for each touched position, with no padding anywhere.

  | part | field | type |
  |---|---|---|
  | header | `frame` | `Int64` |
  | | `writer` | `Int32` |
  | | `n` | `Int32` |
  | entry, `n` times | `position` | `Int32` |
  | | the value | its `sizeof` bytes |

  - It is D-176's record written as bytes. `writer` is the index into
    `schemas`, and `n` counts the entries, so the decode allocates a
    record's `entries` once.
  - Every record holds its frame. Rejected: the frame written once for the
    writers drained in it, which saves 8 B a record and needs a second kind
    of record.
  - A zero `writer` ends a page, since a mapped page is zeroed and an index
    starts at 1. The decode also stops where no header fits. Rejected:
    `n == 0` as the mark. A hand-built trace can hold a record with no
    entries, and replay re-records it.
  - There is no alignment rule. `unsafe_load` and `unsafe_store!` pass an
    alignment of 1 to `pointerref` and `pointerset`. A `Float64` and an
    `NTuple{3,Float64}` stored and loaded at an odd address on 1.13.5.
  - A value is written whole. The padding bytes of a struct such as
    `Tuple{Bool,Float64}` are then undefined. Nothing compares two traces
    byte by byte.
  - Rejected: a mask with the touched values packed behind it. It is
    smaller for a dense writer, 49 B against 64 B for four `Float64`. But
    its size follows the surface's width again, 38 B of mask for a greedy
    claim of 300 faces with one edit, against 28 B for the whole record
    here. Its decode also needs each writer's width.
  - Rejected: narrower integers. A `UInt16` position saves 8 B on four
    inputs and adds a limit to explain.
  - **Only the write and the decode know the layout.** Every test reads
    through `trace(sim)`. A later change then costs those two functions and
    their test, and a file format is free to differ, since a save runs at a
    stopped point and can walk the storage into another form. Left to "Log
    and trace persistence" for that reason:
    - A version and a checksum, which belong to a file's header.
    - A byte length in the header. A file must spell each position's type
      in a form that survives a session, and that spelling gives each
      value's size, so the length is probably redundant.
    - Values written leaf by leaf, through the walk of `src/leaves.jl`. A
      file will likely take it, since a list of primitive leaves is
      portable where a struct's padding is not, and it gives equal runs
      equal bytes. A file-backed mapping would make the storage's bytes the
      file's, and the layout would change with that ruling.
  - The risk is that a raw load trusts the types by position. Where the
    list and the bytes disagree, the decode returns wrong values of the
    expected type and no error. One function writes and one decodes, and
    both take the types from one function (below).
  - The gate does not guard a raw store. It runs under
    `--check-bounds=yes`, which turns every `@inbounds` of the tree back
    into a check, and a raw store has none to turn back. The fit test is
    the write's one bound, and a comment on the write says so.
  - Owed: a round-trip test with a padded struct, an enum, a `Bool` and an
    `SVector` in one writer. It includes a record that fills a page exactly
    and one that misses the fit by a byte, the two cases the gate cannot
    catch.
  - Considered and not taken: a line in `../rules/code_rules.md` that
    names the trace's write and its decode as the only raw-memory sites
    beside the `unsafe_wrap` in `_mapped`. It would list functions in a
    second place and forbid what nobody proposes, and the comment carries
    the trap where its reader is. It is taken up again if a raw site
    appears outside the trace and `_mapped`.

- **The pages.** Ruled on 2026-12-20.
  - A page is 1 MiB, provisional until the mapping inside the loop is
    measured. A mapping reserves addresses, so its own cost hardly follows
    its size. The size sets three other things.
    - How often the loop maps. The dense case above writes 64 kB a second,
      so 1 MiB lasts 16 s.
    - What a door adds to the mapped count. A default log already reserves
      at least 24 MB a door, 360 B a slot for the status of two writers
      over 65 538 slots. On 16 GB that is a door's collection about every
      40 doors. A page of 1 MiB adds 4%, and one of 64 MiB would triple it.
    - What Windows commits, which is the whole mapping.
  - If a mapping in the loop breaks a deadline, a larger page only makes
    the late frame rarer. The answer is then a spare page mapped ahead.
  - Rejected for now: pages that grow geometrically. They serve the short
    run and the long one, and they add a policy before a figure asks for
    it.
  - The door maps the first page, beside the log's reservation and before
    the install. The first staged frame then pays for none. A refused
    mapping is the log's refusal with another argument,
    `ArgumentInvalid(call = door, reason = :reservation, argument = :trace)`,
    with the old run intact. Under `trace = false` nothing is mapped, and
    the placeholder run of a new `Simulation` maps nothing.
  - The fit test is exact. The write first sums the record's bytes and its
    `n` over the mask, then tests the fit, then writes. That is two scans
    of the mask, as `_record!` has today. A page's end wastes less than one
    record.
    - Rejected: a new page whenever the writer's largest record might not
      fit, which is one constant comparison. A writer whose largest record
      is half a page or more would then start a page for almost every
      record, even one that touches a single face.
  - A page is the larger of 1 MiB and the largest record, the header and
    every position with its value, over the trace's writers. The door
    computes it once. No model is refused and no diagnostic is added.
  - A record allocates nothing. A new page allocates the array over its
    mapping, its finalizer and a place in the page list, all kept until
    the run is replaced.
  - The pages count in `LOG_MAPPED`, and the door's collection frees a
    dropped trace. The trace has no ceiling, so no advisory is reported,
    as for the log under `log_max = Inf`.
  - The simulation's `show` gains no line for the trace in this step.

- **The types by position.** Ruled on 2026-12-20. Only the decode needs
  them, since the batch's own type serves the write. They are not kept.
  `trace(sim)` derives them from the layout and the trace's `schemas`,
  through one function that `Writer`'s constructor calls too.
  - A face's type is a fact of the layout. The layout belongs to the
    model, and a simulation holds one model for its life. An `attach!` or
    a `detach!` after the run replaces handles and the harness writer, and
    changes no face's type.
  - The write and the decode then rest on one function and not on two
    lists kept in step, which narrows the risk named under the layout.
  - A replay's inherited writers need no case of their own. Replay builds a
    `Writer` over the layout for each recorded schema, and converts every
    value to that writer's types before it applies the batch.
    `_check_schemas!` runs ahead of the door, so every inherited face is in
    the layout.
  - Rejected: a list parallel to `schemas`, built at the door.
  - Rejected: a read of `Writer.types` from the roster. The roster may
    change once the run has stopped, and D-524 leaves the run's trace as
    it was.
- **`RunTrace`, and an immutable `Trace`.** Ruled on 2026-12-20. The run
  holds a `RunTrace`: the header, `schemas`, the pages, a page's size, the
  bytes used in the last page, and `frames`. The name follows `RunLog`. It
  takes no type parameter, so `Run.trace` stays concrete.
  - `Trace` becomes an immutable `struct` whose `header` is a `Checkpoint`.
    It was mutable only as the live trace, whose header the door writes
    late and whose `frames` each drain advances. `trace(sim)` is refused
    before the header exists. The four-argument constructor that the
    tests' hand-built traces call does not change.

- **Replay re-records through the drain's own function.** Ruled on
  2026-12-20. A replay thunk applies its batch and records it, through one
  function that `_drain!` calls too, so the two paths cannot differ in
  what they record or in its order. Today `_replay_drain!` pushes a
  `TraceBatch` with a copy of the record's `entries`, an object and a
  vector for every record in the loop. §12.7 calls a paced replay with a
  visualizer session playback, so that loop may be paced.
  - The thunk takes the run's trace as its argument. `replay!` compiles the
    feed ahead of the door, so that every refusal precedes any write
    (D-391), and the door builds the `RunTrace` after it. Under
    `trace = false` the argument is `nothing`, and the thunk applies alone.
  - The record takes its frame from the trace's `frames`, which `drain!`
    advances ahead of both paths. A replayed record applies at its own
    frame, so the two agree.
  - `ReplayRecord` holds the frame, the writer's index and the thunk. It
    drops the `TraceBatch`, which the re-record and the sort alone read.
  - Replay re-records the batch it applied, converted to the target's
    declared types, where today it copies the recording's boxed values.
    The storage leaves no choice, since the bytes of a position hold its
    declared type. The fingerprint holds every cell's type (§11.5), so a
    target with another root-input type is refused ahead of this, by a
    reading of the spec and not of `_check_checkpoint!`. What remains is a
    hand-built or edited trace: an entry `1 => 1` on a `Float64` face
    comes back as `1 => 1.0`, and the two compare equal. §12.7's "a
    complete, valid trace of itself" holds.
  - A record with no entries, which a hand-built trace can hold, is
    written with `n = 0` and decodes to an empty record, as today.
  - A continuation's own drains record into the same `RunTrace`, behind
    the inherited schemas, as today.
  - Owed: a replayed drain allocates 0 B. The line of `test_trace.jl` that
    pins each feed entry's `record` goes, and the round trips through
    `trace` cover it.
  - Out of scope: the entry pass, which still builds a closure for every
    record. That is the packed feed, deferred above.

- **A page refused mid-run ends the run `errored`.** Ruled on 2026-12-20,
  as for the log under `log_max = Inf`. The throw comes from inside the
  drain, so the cursor names the `:drain` phase and the frame. The door
  maps the first page, so this concerns a later one.
  - A mapping of 1 MiB is refused when the process is out of address space
    or of commit: under a `ulimit -v`, on Linux under strict overcommit, or
    on Windows with its page file full. An ordinary allocation is then
    about to fail too, and that ends a run `errored` as well. None of the
    three was run.
  - Under a finite `log_max` the log maps nothing in the loop. The trace's
    page is then the one mapping a default run makes there.
  - Rejected: recording stopped and the run kept. A truncated trace looks
    complete, so `trace(sim)` would have to refuse or mark the gap. The
    trace is the primary data and on by default (D-029), and it would stop
    without the user having asked. It also costs a sixteenth kind in
    `KindCounts`, in every writer's row of the status log. A user who would
    rather lose the trace than the run has `trace = false`.
  - **The drain records before it applies.** Today `_drain!` applies and
    then records, so a refused page would leave a batch in the table that
    the trace lacks. With the record first, a refused page throws before
    the table is touched, and the trace never lacks a batch the table
    holds. The order lives in the one function the replay thunk calls too.
  - A refused mapping leaves nothing to release. `_mapped` raises its error
    before it counts the bytes.
  - Afterwards `trace(sim)` decodes what was recorded: every frame before
    the failing one, and the failing frame's batches from the writers
    drained ahead of the refusal. `frames` names the failing frame, as
    after any error in a frame. The refused writer's batch is lost. It was
    taken from its staging cell and neither recorded nor applied.
  - The error's message suggests a replay to reproduce it, as for the
    log's refusal. A fresh process has the memory, so the hint is beside
    the point. The message stays as it is.
  - `Trace`'s docstring and the doors' say that the run ends `errored`, as
    the log's does for `log_max = Inf`.
  - Owed: a probe on a mutated tree that refuses the second page and reads
    the lifecycle, the cursor, `trace(sim)` and the table. The log's
    refusal has `20261214_run_log/probes/page_refused.jl` and no test,
    since the suite cannot refuse a mapping. No hook is added to `src/`
    for a test.

- **Scope and process.** Ruled on 2026-12-20. The user put this step ahead
  of staging's the same day.
  - *One increment, one code commit.* The prototype is the implementation
    (`../rules/increment_rules.md`): one record and no brief, in
    `20261220_trace_storage/`. Step 1 landed as two commits because 168
    test calls had to move first. Here the tests read through `trace(sim)`
    and hardly change.
  - *In.* `RunTrace` and its pages, the write, the decode in `trace(sim)`,
    the immutable `Trace`, the function for a face's types that `Writer`
    shares, the function that records and applies for `_drain!` and the
    replay thunk, `ReplayRecord`, the door's first page with its refusal,
    the tests and the docstrings.
  - *Out.* Staging, a `Trace` that decodes on access, the packed feed, a
    line in `show`, persistence, and the log's index list under
    `log_max = Inf`, which is under "Open after both".
  - *The docs.* They landed on 2026-12-20, ahead of the prototype, as
    D-543 with its passages in §9.8, §11.5, §12.6, §12.7, the glossary and
    Appendices B and C. D-176, D-391, D-524, D-530 and D-531 are annotated.
    The first ruling placed the docs after the readings round, and the user
    moved them ahead the same day, so the prototype conforms to a landed
    spec. After that round the cure's figures join D-543's Rationale, and
    a reading that changes a shape amends the spec, before any push. The
    spec fixes neither the record's layout nor a page's size. Both stay in
    this section and go to the increment's record. The prototyper reports
    each spec sentence its build contradicts, as a reading.
  - *The accepting figures.* Three pass or fail:
    1. The full gate and the examples' tests pass.
    2. A drain that records allocates 0 B, for a dense writer, for a writer
       of 300 faces with one touched, and for a replayed record.
    3. The trace costs the collector nothing. On the staging device of
       `rt2.jl`, in `../reports/20261219_lateness_quiet/harness/`, at 80%
       load for 60 s, the run with the trace on matches the run under
       `trace = false` in collections, total pause and live heap. Today the
       first has 19 to 21 ms of pause in 4 to 5 collections and the second
       1.7 ms in 3. The prototyper proposes the tolerance from three
       repeats, as step 1's did. Staging still allocates 1.5 kB a frame
       until its own step, so collections remain, and the comparison is
       with the trace-off row for that reason.

    Reported and not gated: the figures the prototype owes, below,
    lateness on the paced rows, the compile time of the write for a writer
    of 300 faces, and what the first page adds to a door.
  - The paced rows run last, alone on the machine.

Figures the prototype owes:

- The mapping of a page inside the loop, alone and as the worst frame at a
  page's end in a paced run. Step 1's decision 9 lists it among the
  figures to report for the log, and neither its notes nor its probes hold
  one. The log under `log_max = Inf` maps through the same `_mapped`, so
  the figure serves it too.
- `trace(sim)` after a long dense run: its time, its bytes and its count of
  objects.

What §11.5 owed, all landed with D-543:

- "One small allocation per drained batch, plus the values boxed into that
  allocation" became no allocation.
- The comparison with the snapshot that publication allocated went, since
  publication allocates none (D-540).
- "Tens of MB per hour worst case" did not hold for a device that stages
  at every frame at 1 kHz: 2.2 GB an hour on the heap in the old records,
  and about 230 MB in the storage.

## Open after both

- **Staging's garbage, and the trace's kept records.** Measured on
  2026-12-19, in sections 5.1 and 5.6 of
  `../reports/20261219_lateness_quiet/report.md`: 2.1 kB and 48 objects a
  staged frame for four inputs, and collections of 3.8 to 6.8 ms. The user
  made them this item's next two steps on 2026-12-20, staging first, and
  put the trace ahead later that day. `../pending.md`'s bullet holds their
  state. The trace's rulings are in
  "The trace's kept records" above.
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
