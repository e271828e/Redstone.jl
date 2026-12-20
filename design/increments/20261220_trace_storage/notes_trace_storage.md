# The trace's storage: the increment's notes

The trace's step of `../roadmap_publication_garbage.md`. The prototype is
meant to be the implementation, so this file becomes the increment's record
and there is no brief. It holds the rulings, which stood in that roadmap
until it was pruned on 2026-12-20, and what the spec and the log do not
carry.

## State, 2026-12-20

Stage reached: the rulings are made and the docs have landed. No prototype
is launched, and no scratch exists.

| what | commit |
|---|---|
| the storage ruled, and what was open before a prototype | `3644c44f` |
| the record's layout | `b910a963` |
| the pages | `f8415946` |
| the types by position, `RunTrace`, replay's re-record, a page refused mid-run | `78b7bcb5` |
| the trace ahead of staging in the work order | `c5826385` |
| scope, process, accepting figures, and the unbounded log's index list | `e4d6979a` |
| the comment on `_claim_slot!` | `b0cba041` |
| D-543 and its spec passages | `5ee05944` |

- None of these is pushed. `origin/master` stands at `ea8f576c`.
- The gate has not run on the tip. The routed subset for `src/dataplane.jl`
  passed at `b0cba041`, 1952 assertions in seven files. Every later commit
  touches `design/` alone.
- The inspector's source and tests name neither `Trace`, `TraceBatch`,
  `trace(` nor `replay!`, by a grep on 2026-12-20. No pin bump is expected,
  and the prototyper confirms it.

## Where each ruling lives

- **"The rulings" below** holds every ruling with its rejected
  alternatives: the storage, `Trace` as an eager value, the record's layout,
  the pages, the types by position, `RunTrace` and the immutable `Trace`,
  replay's re-record, a page refused mid-run, and the scope, the process and
  the accepting figures.
- **D-543** holds the design content, with its passages in §9.8, §11.5,
  §12.6, §12.7, the glossary and Appendices B and C. D-176, D-391, D-524,
  D-530 and D-531 are annotated.
- **This file alone** holds what the spec does not fix: the record's
  layout, a page's size, the exact fit test, `RunTrace`'s fields,
  `ReplayRecord`'s shape, the one function that records and applies, and the
  tests, the probes and the figures owed.
- **`../../pending.md`** holds the stage reached, on the bullet "The trace's
  kept records".

## For the coordinator who launches the prototype

The pipeline is `../../rules/increment_rules.md`'s. The points below are what
this arc adds to it.

- **The worktree.** A fresh `git worktree` under
  `../Redstone.jl-worktrees/trace_storage/`, from the tip, with the root
  `Manifest.toml` copied in. Its probes and the prototyper's notes sit beside
  it there.
- **What the prototyper reads first.** `../../rules/code_rules.md` whole,
  `../../rules/docstring_rules.md` for the docstrings of `Trace`, `trace` and
  the doors, "The rulings" below, D-543, and §9.8 and §11.5 through the
  spec's outline.
- **What is ruled and what is a seam.** Every point of "The rulings" is
  ruled. The seams the prototyper reads and reports are few:
  - the name of the function that records and applies, and of the one that
    gives a face's types;
  - whether `LOG_MAPPED` and its helpers keep names that say "log" once they
    count a trace's pages;
  - how `Run`'s docstring and the doors' word the new refusal;
  - anything in D-543 or the spec that its build contradicts.
- **The page's size is provisional.** It stands at 1 MiB unless the mapping
  measures badly. If the worst frame at a page's end passes the 200 µs
  tolerance, the prototyper reports the figure and builds no spare page. A
  spare page mapped ahead is a design change, and it waits for the user.
- **The tests owed.** A round trip over a padded struct, an enum, a `Bool`
  and an `SVector` in one writer, with a record that fills a page exactly and
  one that misses the fit by a byte. A drain that records allocates 0 B, for
  a dense writer, for a writer of 300 faces with one touched, and for a
  replayed record. The line of `test_trace.jl` that pins each feed entry's
  `record` goes. Each pin names the mutant that turns it red.
- **The probe owed.** A page refused mid-run, on a mutated tree that refuses
  the second page, as `../20261214_run_log/probes/page_refused.jl` did for the
  log. It reads the lifecycle, the cursor, `trace(sim)` and the table. No
  hook enters `src/` for it.
- **The figures.** "The rulings" lists the three that pass or fail and those
  reported. The paced rows use `rt2.jl` of
  `../../reports/20261219_lateness_quiet/harness/`, which takes the door's
  keywords as options. They run last, alone on the machine, under the user's
  rules for a timing run.
- **After the readings round.** The cure's figures join D-543's Rationale.
  Two sentences of §11.5 hold estimates to replace with what is measured:
  "about a quarter of a gigabyte per hour", and "several times the bytes the
  run holds" for a decode. §11.5 also still says the format costs "about 2×"
  on a dense writer, where the layout gives about 1.5 times.
- **Nothing is pushed** before the user has verified the arc's diff.

## The rulings

All ruled by the user on 2026-12-20. The fault and its figures are in sections
5.1 and 5.6 of `../../reports/20261219_lateness_quiet/report.md`. Every figure
below is estimated from sizes that report measured, and none is timed.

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
    log's thinning (`../20261214_run_log/rulings_run_log.md`, decision 8).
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
    `../../reports/20261214_bits_only_signals/report.md`, section 8, and the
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
    of a second, by a scaling of the figures under decision 8 of
    `../20261214_run_log/rulings_run_log.md`.
  - The spec and the docstring do not promise that the returned `batches`
    can be appended to. A read-only vector can then replace the `Vector`
    without a break.
  - Deferred to "Log and trace persistence" in `../../pending.md`: a `Trace`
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
  - Considered and not taken: a line in `../../rules/code_rules.md` that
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
    refusal has `../20261214_run_log/probes/page_refused.jl` and no test,
    since the suite cannot refuse a mapping. No hook is added to `src/`
    for a test.

- **Scope and process.** Ruled on 2026-12-20. The user put this step ahead
  of staging's the same day.
  - *One increment, one code commit.* The prototype is the implementation
    (`../../rules/increment_rules.md`): one record and no brief, in
    `../20261220_trace_storage/`. Step 1 landed as two commits because 168
    test calls had to move first. Here the tests read through `trace(sim)`
    and hardly change.
  - *In.* `RunTrace` and its pages, the write, the decode in `trace(sim)`,
    the immutable `Trace`, the function for a face's types that `Writer`
    shares, the function that records and applies for `_drain!` and the
    replay thunk, `ReplayRecord`, the door's first page with its refusal,
    the tests and the docstrings.
  - *Out.* Staging, a `Trace` that decodes on access, the packed feed, a
    line in `show`, persistence, and the log's index list under
    `log_max = Inf`, which is under "Open after both" in
    `../roadmap_publication_garbage.md`.
  - *The docs.* They landed on 2026-12-20, ahead of the prototype, as
    D-543 with its passages in §9.8, §11.5, §12.6, §12.7, the glossary and
    Appendices B and C. D-176, D-391, D-524, D-530 and D-531 are annotated.
    The first ruling placed the docs after the readings round, and the user
    moved them ahead the same day, so the prototype conforms to a landed
    spec. After that round the cure's figures join D-543's Rationale, and
    a reading that changes a shape amends the spec, before any push. The
    spec fixes neither the record's layout nor a page's size. Both stay in
    this file. The prototyper reports
    each spec sentence its build contradicts, as a reading.
  - *The accepting figures.* Three pass or fail:
    1. The full gate and the examples' tests pass.
    2. A drain that records allocates 0 B, for a dense writer, for a writer
       of 300 faces with one touched, and for a replayed record.
    3. The trace costs the collector nothing. On the staging device of
       `rt2.jl`, in `../../reports/20261219_lateness_quiet/harness/`, at 80%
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
  page's end in a paced run. Decision 9 of
  `../20261214_run_log/rulings_run_log.md` lists it among the figures to
  report for the log, and neither its notes nor its probes hold one. The log under `log_max = Inf` maps through the same `_mapped`, so
  the figure serves it too.
- `trace(sim)` after a long dense run: its time, its bytes and its count of
  objects.

## Open

- The unbounded log's index list, under "Open after both" in
  `../roadmap_publication_garbage.md`. Its
  probe is `probes/order_inf.jl`, with its output beside it. It is no part of
  this increment.
- Staging's garbage, the step after this one.
- A `Trace` that decodes on access and a packed replay feed, deferred to "Log
  and trace persistence" in `../../pending.md`. That bullet gains its
  question when this increment lands: what a loaded trace is in memory, and
  whether replay reads it packed.

## Scratch

None yet. `../Redstone.jl-worktrees/pooled_snapshots/` holds two worktrees of
step 2, which is pushed. They are another unit's and were left as found.
