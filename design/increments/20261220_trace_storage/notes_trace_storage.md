# The trace's storage: the increment's notes

The trace's step of `../roadmap_publication_garbage.md`. The prototype is the
implementation, so this file is the increment's record and there is no brief.
It holds the rulings, which stood in that roadmap until it was pruned on
2026-12-20, what the spec and the log do not carry, and the record of what
was built and measured.

## State, 2026-12-21

Stage reached: the code is committed, reviewed cold, fixed, and the fix is
verified by the reviewer. What is left is the user's: a word on the
coordinator's rulings, the reading of the arc's diff, and the push. The
scratch is cleared after the push.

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
| the measured figures in §11.5 and D-543's Rationale | `1bb7072e` |
| this record, with the patch and the probes | `2496c166` |
| the code | `ee83d5ba` |
| the stage on the bullet, and the question on the persistence bullet | `4e2f5b46` |
| `trace` refused while the simulation runs, in §11.5, Appendix B and D-543 | `8be7e2ca` |
| the review's fixes | `a33e5ae1` |

- None of these is pushed. `origin/master` stands at `ea8f576c`. The arc to
  read is `18f74fac..HEAD`.
- The gate passed on `a33e5ae1` with 13 752 assertions in 37 files, and the
  examples with 344. Every later commit touches `design/` alone.
- The user was away for the readings round and the review, and delegated
  both. The coordinator's rulings wait for the user's word:
  - the seven readings, the third figure's tolerance and the two accepted
    survivors, under "Rulings of the readings round" and "The cold review";
  - above all R5, the door's order with no collection at a refused page,
    and the refusal of `trace` while the simulation runs, which changes
    what a call does and added a bullet to D-543's Position.
- The paced rows ran on the prototype's worktree, before the review. The
  fix renames locals in the write and adds one check to `trace`, so the rows
  were not run again.
- The inspector's source and tests name neither `Trace`, `TraceBatch`,
  `trace(` nor `replay!`. The prototyper confirmed it, and no pin bump is
  owed.

## Where each ruling lives

- **"The rulings" below** holds every ruling with its rejected
  alternatives: the storage, `Trace` as an eager value, the record's layout,
  the pages, the types by position, `RunTrace` and the immutable `Trace`,
  replay's re-record, a page refused mid-run, and the scope, the process and
  the accepting figures.
- **D-543** holds the design content, with its passages in §9.8, §11.5,
  §12.6, §12.7, the glossary and Appendices B and C. D-176, D-391, D-524,
  D-530 and D-531 are annotated.
- **"Rulings of the readings round"** holds the coordinator's rulings on the
  prototype's seven readings and on the third figure's tolerance.
- **This file alone** holds what the spec does not fix: the record's
  layout, a page's size, the exact fit test, `RunTrace`'s fields,
  `ReplayRecord`'s shape, the one function that records and applies, and the
  tests, the probes and the figures.
- **`../../pending.md`** holds the stage reached, on the bullet "The trace's
  kept records".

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

## Rulings of the readings round, 2026-12-20

The coordinator's, made overnight on the user's delegation. The user confirms
or reverses each when the arc's diff is verified. The prototype's phase A
report gave seven readings, and none changes a ruled shape.

- **R1. `_record_and_apply!` records and applies.** Accepted. The name states
  the order, which is the ruling the function exists to hold. Rejected: a
  coined verb such as `_enter_batch!`, which hides the order.
- **R2. `_face_types(layout, faces)` gives the faces' types.** Accepted.
  Rejected: `_root_input_types`, longer for the same content.
- **R3. `LOG_MAPPED` and its helpers keep their names.** Accepted. Their
  docstrings now say that they count logs and traces, and §9.8 words it the
  same way, "they count with the logs'". Rejected: a rename to a neutral name.
  It touches `src/dataplane.jl`, `src/sim.jl`, `src/linearize.jl`,
  `src/precompile.jl` and about 20 lines of `test/test_log.jl`, none of them
  this increment's own, and it can land alone later as a mechanical sweep.
- **R4. `init!`'s docstring words the refusal, and the other doors defer to
  it.** Accepted, since `overlay!`, `restore!` and `replay!` already defer to
  `init!` for the five recording keywords, the log's refusal among them.
  `Trace`'s docstring says that a refused page ends the run `errored`.
  Rejected: the paragraph repeated in each door.
- **R5. The door reserves the log first and the trace's page second, and a
  refused page runs no collection.** Accepted as built, and the one reading
  with a cost.
  - The order follows from the log's refusal. That refusal collects, to free
    what it had mapped, and a page the door already holds would survive the
    collection, since the door's frame roots it. The test "a refused
    reservation leaves the old run" then reads 1 MiB too many.
  - The cost: when the page is refused, the log the door has just reserved
    stays mapped until a later collection. It is counted, so the next door's
    collection sees it, and a retry that the system refuses at the log
    collects it.
  - A page of 1 MiB refused just after a log of 24 MB or more was granted is
    the rarest of the refusals. §9.8 promises the collection for the log's
    refusal alone, so no spec sentence is denied.
  - Rejected: one `@noinline` frame that maps both and collects on either
    refusal. It needs a marker to tell the refused argument, for a case no
    test can reach. The hunks under it are `_reserve_log`, `_mapped_log` and
    `_reserve_trace` in `src/sim.jl` and the five doors' calls.
- **R6. The decode loads each value behind a function barrier, its address in
  a reused `Ref`, and builds each entry as `Pair{Int,Any}`.** Accepted. The
  plain form made 26 objects a record, and this one 14, which is the count of
  the heap record it replaces (`probes/decode.out`, `probes/decode_r2.out`).
- **R7. The write compiles in the first frame that drains.** Accepted, with
  no change. A writer of 300 faces pays about 300 ms there, beside the 733 ms
  that the frame already pays for `_apply!`. Compiling a writer's drain at the
  door would cure both and is outside this increment. It is listed under
  "Found beside the increment".
- **§11.5's "about 2×" stays a factor of two.** The record of four `Float64`
  takes 64 B for 32 B of values. The sentence gives the position beside each
  value as the whole reason, which accounts for 1.5 times, and it gains the
  record's header. The spec still fixes no layout.
- **The suite keeps one survivor.** The mutant that applies a batch before it
  records it turns no test red, since the order shows only at a refused page.
  The probe `page_refused.jl` shows it.

- **The third figure's tolerance.** On the medians of three repeats, the
  trace on against `trace = false`: collections within 1, total pause within
  0.5 ms, live heap within 20 MB. It is the prototyper's proposal, accepted.
  The repeats under `trace = false` spread by 1 collection, 0.2 ms and 20 MB
  among themselves, and the fault was a difference of 19 ms.
- **The page stays at 1 MiB, and no spare page is built.** The frames that
  mapped a page started 13 to 19 µs late, against the tolerance of 200 µs.
  The point that waited for the user does not arise.

## The accepting figures

Measured on 2026-12-20 in the prototype's worktree, `18f74fac` with the
patch.

1. The gate passes with 13 744 assertions in 37 files, and the examples with
   344 (`probes/prototyper_notes.txt`). The routed subset has 1966, where it
   had 1952 at `b0cba041`.
2. A drain that records allocates 0 B: for a dense writer of four `Float64`,
   for a writer of 300 faces with one touched, and for a replayed record.
   The tests read it through `allocated_bytes` under the gate's flags.
   `phase_bodies` does not reach the drain, so the tests measure `drain!`
   and the top hook themselves.
3. The trace costs the collector nothing, under the tolerance ruled above.
   The rows are `log=off device=hil busy=0.8 seconds=60 cells=10240 hz=1000`,
   three interleaved repeats each on a quiet machine, the display asleep.
   Each cell is the least, the median and the greatest of the three. `base`
   is the tree at `18f74fac`, run the same night.

   | row | collections | total pause, ms | longest pause, µs | live heap, MB | frames over 200 µs late | overruns | worst lateness, µs |
   |---|---|---|---|---|---|---|---|
   | trace on | 4/5/5 | 2.38/2.41/2.81 | 1137/1345/1500 | 48/56/57 | 8/17/19 | 5/6/9 | 1061/1246/1429 |
   | `trace = false` | 4/4/5 | 2.51/2.66/2.71 | 1244/1698/1759 | 45/53/65 | 10/11/11 | 4/4/5 | 1142/1636/1697 |
   | `base`, trace on | 5/5/5 | 20.51/21.42/21.58 | 4855/5007/5144 | 66/67/75 | 93/120/132 | 6/7/8 | 4792/4926/5038 |

   - The medians differ by 1 collection, 0.25 ms and 3 MB, so the figure
     passes.
   - The two worktree rows allocate 1504 B a frame, which is staging's, and
     `base` 2137 to 2180 B. A collection comes about every 13 s, so a run of
     60 s holds 4 or 5 by its phase.
   - Lateness is reported and not gated. The frames left late follow
     staging's collections in both rows. With three repeats, 17 against 11
     late frames and 6 against 4 overruns do not separate the rows, and the
     worst frame is the earlier one with the trace on.
   - The raw output and the tables are in `results/`, and the harness in
     `harness/`. `harness/rt2.jl` is the report's with `page_frames` added.

## The figures reported

From `probes/figures_unpaced.out`, `probes/compile300.out`,
`probes/decode_r2.out` and `results/`.

- **A record's size.** 64 B for four `Float64` and 28 B for one face of 300,
  as estimated. The largest record of the writer of 300 faces is 3616 B, so
  its page stays at 1 MiB.
- **A mapping alone.** `_reserved` for one page takes 0.63 µs at the median
  and 4.1 µs at worst, of 500. The log under `log_max = Inf` maps through
  the same function.
- **A write that maps a page** takes 1.8 µs at the median and 7.8 µs at
  worst, of 40. Any other write takes 0.042 µs at the median.
- **The first touch of a page.** The system backs a mapping in pieces of
  16 KiB as each is first written, one about every 204 to 256 records. All
  64 of a page, touched at once, take 40 µs at the median.
- **The worst frame at a page's end.** In the three paced runs with the
  trace on, the 12 frames that mapped a page started 12.5 to 18.7 µs late.
  The 288 frames of each run that first wrote to a new piece started 4.5 to
  6.7 µs late at the median and 31 µs at worst. The other frames started 0.3
  to 2.5 µs late at the median. The harness finds those frames from
  `trace(sim)` by the fit rule, with no hook in `src/`, and its count of
  pages matched the run's in each run.
- **`trace(sim)` after an hour at 1 kHz**, four `Float64` inputs and 3.6
  million records: 2.11 s, 1405 MB allocated and 50.4 million objects. The
  storage holds 230.7 MB in 220 pages. A full collection takes 64 ms while
  the value lives and 9 ms once it is dropped. Six minutes scale by a tenth.
- **The write's compile time** for a writer of 300 faces: the first frame
  that drains takes 1030 to 1039 ms with the trace on and 733 ms with it
  off, in a fresh process. The first `trace(sim)` takes 52 ms.
- **The first page at a door.** `init!` of a small model takes 18.5 µs with
  the trace on and 16.8 µs with it off, at the median. The door maps
  1 048 576 B more.

## The shape built

- `_face_types(layout, faces)` (`src/dataplane.jl`) gives each face's
  declared type. `Writer`'s constructor and the decode call it.
- `_record_and_apply!(table, addrs, batch, trc, writer_index)`
  (`src/dataplane.jl`) records and then applies. `_drain!` and the replay
  thunk call it.
- `RunTrace` (`src/trace.jl`) holds `header`, `schemas`, `pages`,
  `page_bytes`, `used` and `frames`. Its constructor sizes the page as the
  larger of `TRACE_PAGE_BYTES` and the largest record of its writers, and
  maps the first page through `_reserved`.
- `_record!(::RunTrace, writer_index, batch)` writes the layout ruled above.
  `_record_size` and `_store_entries!` are generated unrolls over the batch.
  A comment says that the fit test is the write's one bound.
- `_decoded_batches(trc, layout)` decodes for `trace(sim)`. It stops a page
  at a zero writer index or where no header fits.
- `Trace` is an immutable struct whose `header` is a `Checkpoint`.
- `ReplayRecord` holds `frame`, `writer` and `thunk`. `_replay_thunk` returns
  a function of the run's trace, and `_replay_drain!` calls it with
  `sim.run.trace`.
- `_reserve_trace(sim, call, inherited, trace_switch)` (`src/sim.jl`) builds
  the `RunTrace`, or returns `nothing` under `trace = false`. It turns a
  refused mapping into `ArgumentInvalid` with the reason `:reservation` and
  the argument `:trace`. Each door calls it right after `_reserve_log`:
  `init!`, `overlay!`, both methods of `restore!`, and `replay!`.
- `_open_run!` and `_enter_checkpoint!` take the `RunTrace` and write its
  header and `frames`. `Run.trace` is a `Union{Nothing,RunTrace}`.
- `LOG_MAPPED`, `LOG_KEPT` and their helpers keep their names and count the
  trace's pages too.

## What the tests pin

`test/test_trace.jl` gains two testsets. The first holds a padded struct, an
enum, a `Bool` and an `SVector{3,Float64}` in one writer, with records of
77, 72, 24, 44 and 21 B. A page is filled exactly by 13 616 records of 77 B
and 2 of 72 B, and missed by a byte with 13 616 of 77 B, one of 24 B and one
of 44 B. The second holds the three drains that allocate nothing.

`probes/mutants.py` applies each mutant alone to a copy of the worktree, and
`probes/mutants.out` is its output.

| property | mutant | what goes red |
|---|---|---|
| a record that fills a page exactly stays in it | `>` becomes `>=` in the fit test | the count of pages |
| the fit test bounds the write | the test admits one byte more | the worker dies on a segmentation fault |
| a new page starts at its head | the cursor not reset | the worker dies on a segmentation fault |
| an entry is a position and its value | one byte more a stride | the worker dies on a segmentation fault |
| a zero writer ends a page | no stop at a zero writer | 48 errors |
| the position stored | a wrong position | 32 failures and 5 errors |
| `n` counts the entries | `n - 1` | 39 errors |
| a record holds its frame | `frames - 1` | 11 failures and 31 errors |
| each value decodes in its declared type | `Float64` for every face | the round trip of the four kinds |
| a drain that records allocates nothing | one allocation a record | the three allocation checks |
| a replayed record allocates nothing | one allocation in the thunk | the replayed check |
| replay re-records | the thunk applies alone | the replayed read-back and the replay tests |
| the door maps the first page | the first page mapped at the first record | the count of pages after the door |
| `trace = false` maps nothing | a page mapped under it | `test_log.jl`'s mapped bytes at each door |
| the drain records before it applies | the batch applied first | nothing; the survivor ruled above |

- `test_trace.jl` loses the line that pinned each feed entry's `record`.
- `test_log.jl` adds the trace's bytes to its two sums of mapped bytes.
- `test_dataplane.jl` and `test_roster.jl` drop `trace = false` from three
  allocation checks. Those drains now record and still read 0 B.
- No test pins a page refused mid-run. `probes/page_refused.jl` does, on the
  worktree with `probes/wt_refuse.patch`, and `probes/page_refused.out` is
  its output:
  - `step!` threw a `StepError` over a `SystemError`. The cursor names the
    `:drain` phase, the loop and boundary 13 107.
  - The lifecycle is `errored`.
  - `trace(sim)` returns 26 214 records with `frames` at 13 108. Its last
    record is the device's batch of that frame.
  - The table holds the device's batch of frame 13 108 and lacks the
    harness's, which is the one refused.
  - The partial trace replays on a twin to the same values.

## Bookkeeping

- The patch touches `src/dataplane.jl`, `src/sim.jl`, `src/trace.jl`,
  `test/test_dataplane.jl`, `test/test_log.jl`, `test/test_roster.jl` and
  `test/test_trace.jl`, with 388 lines added and 123 removed. It adds no
  file and no dependency.
- `src/sim.jl` routes to the whole suite, so the code commit runs the gate
  and the examples.
- `docs/` and `examples/` hold nothing the change denies. The replay
  tutorial reads `header.frame`, `batches`, `frames` and `schemas`, which
  stand.
- No descriptor changes and the inspector calls none of the names, so no pin
  bump is owed.
- When the code lands, the bullet of `../../pending.md` names the stage, the
  bullet "Log and trace persistence" there gains its question, and the row
  of `../roadmap_publication_garbage.md` its state.

## Out of scope

Staging's garbage. A `Trace` that decodes on access, and a packed replay
feed. A line for the trace in `show`. Persistence. The log's index list
under `log_max = Inf`. A writer's drain compiled at the door.

## The cold review's charter

Read the code commit against "The rulings", the readings round above, D-543
and §9.8, §11.5, §12.6 and §12.7, with an open mind on the shape. Empty is
acceptable. Look above all for:

- a raw store or load that passes a page's end or reads bytes never written:
  the fit test, the cursor at a new page, the zero mark, a record with no
  entries, and a page larger than 1 MiB for a wide writer;
- a raw load from a page that nothing roots at that instant, in `trace(sim)`
  on one task while a door on another replaces the run, and whether a
  `Trace` value or a replay feed can hold anything mapped;
- a case where the types the write stored and those the decode reads differ:
  an `attach!` or a `detach!` once the run has stopped, a replay's inherited
  writers, a continuation that records behind inherited schemas, and a
  `restore!`;
- a path on which the trace and the table disagree, or a replayed record
  takes another frame than the live one did;
- an allocation in a drain that records, for a shape the three checks do not
  hold: mixed types, wide values, more than 32 faces touched;
- pages counted twice or never counted down, and a door that leaves a page
  mapped after a refusal or under `trace = false`;
- a refusal of `replay!` that comes after a write (D-391);
- a comparison the changed tests weakened, and a mutant that survives beside
  the one accepted;
- a sentence of the spec, the docstrings or the tutorial that the code
  denies, and a comment against `../../rules/code_rules.md`.

## The cold review, 2026-12-21

The review of `ee83d5ba` passed the gate on Julia 1.13.5 with 13 744
assertions, the examples with 344 and the docs build. Its probes, its nine
mutants and its notes are in
`/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/review/`, to be
and its scripts and outputs are copied to `review/` here. The rulings are the
coordinator's, as in the readings round.

| finding | ruling |
|---|---|
| 1. `trace(sim)` called while the simulation runs decodes a record the loop is still writing: a `BoundsError`, or an empty or zeroed record with no error | ruled, below |
| 2. `_largest_record` is a third place that knows a record's size, and a comment says two; the page's floor has no test | the comment names it, and a test holds it equal to `_record_size` of a full batch; the survivor is accepted, below |
| 3. the decode's bound `≤` turned `<` survives | accepted as a survivor, below |
| 4. a later page taken from the collector's heap survives | tested: the mapped count rises by a page at the drain that opens one |
| 5. `restore!` of a state under `trace = false` has no test | tested |
| 6. locals named `at` share the name of the exported `at`, and a `T` holds a type that is not the numeric type | renamed, in the code this increment wrote |
| 7. `Trace`'s docstring gives every value its face's declared type, which a hand-built trace need not have | reworded to the traces that `trace` returns |

- **`trace(sim)` is refused as `ServiceLifecycle` while the simulation
  runs.** §12.6 already rules that calls on one simulation do not overlap
  and that a read called while the simulation runs is refused (D-532), and
  `trace` is not among the calls it lists for a running simulation. The
  reads of the state and of the log are refused there (D-488, D-529). The
  code let `trace` through, and before this increment the copy of the
  vector raced with its growth. The refusal costs the loop nothing. It
  lands in §11.5, Appendix B and D-543, whose Position gains it.
  - This is the review's one ruling that changes what a call does. A device
    that read the trace of its own run now meets a refusal.
  - Rejected: a decode beside the loop, behind a cursor that the loop
    publishes. Every drain then stores the cursor and the page count
    atomically, and the page list needs an append that a reader survives.
    D-532 excludes the call, and no use asks for it. The hunks under it are
    `RunTrace`'s fields, `_record!` and `_decoded_batches`.
  - As for the log's readers, the refusal is one check at the call's start
    and no detection (§12.6). An advance that starts behind the check is the
    caller's overlap.
- **The page's floor keeps a survivor.** A page that ignores the largest
  record passes the suite, since no writer there has a record over 1 MiB.
  The fixer makes one bounded attempt at a root input that wide. If its
  model costs the suite more than a few seconds, the survivor stands.
- **The decode's bound keeps a survivor.** `<` for `≤` drops only an empty
  record that ends a page exactly, which a hand-built trace alone can hold.
  The reviewer's `empty_at_end.jl` shows the case right. A test would
  replay about 16 000 frames to pin it.

The fixer landed the rulings as `a33e5ae1`, with the gate at 13 752
assertions and the examples at 344. Each new test goes red with its fix
reverted or its mutant applied. Its attempt at a record over 1 MiB ran past
six minutes before the build, so the page's floor keeps its survivor
(`review/fix_wide_probe.jl`). The reviewer verified the delta and closed the
seven findings:

- `race_running.jl` on the fix made 957 613 calls of `trace(sim)` beside a
  run. All were refused, and the trace after the stop was whole.
- The mutants of findings 1, 4 and 5 now go red. The routed files pass with
  1974 assertions.
- Appendix C's entry for `ServiceLifecycle` left `trace` out of its readers.
  It is added.

The copies under `review/` here keep the absolute paths of the scratch.

## Found beside the increment

- The test of a later page reads `LOG_MAPPED` and then calls `mapped_after`,
  which holds the collector only inside its body. A collection between the
  two would free pages that earlier testsets dropped and turn the test red
  for no fault. `held_through_door` and the test under `log_max = Inf` in
  `test/test_log.jl` have had the same window. The reviewer saw no
  collection there in 200 tries (`review/gc_window.jl`). The cure is a
  helper that holds the collector, reads the count, calls and returns the
  rise, for the three tests.

- A replay feed sorted by frame alone, without the writer's index, passes
  the suite. The order shows only for a hand-built trace whose records of
  one frame stand out of the writers' order and touch one face. The gap is
  older than this increment.
- `trace(sim)` reads the lifecycle and then the run. A door between the two
  hands it a run with no header. It is the overlap that §12.6 leaves to the
  caller, and the old code read the two the same way.
- `src/dataplane.jl` held a local named `at` before this increment, against
  the naming rule.
- The first frame that drains a writer compiles its scatter and its write.
  For a writer of 300 faces that frame takes 733 ms without the trace and
  about 1030 ms with it (`probes/compile300.out`). A paced run would miss
  that deadline by the whole of it. Nothing in `../../pending.md` names it.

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

All under `/Users/miguel/.julia/dev/Redstone.jl-worktrees/trace_storage/`, on
one machine, and cleared after the push.

- `wt/` is the prototype's worktree, detached at `18f74fac`, its diff
  uncommitted. `patches/trace_storage.patch` here is that diff.
- `probes/` holds the probes, their outputs, the harness and the paced
  results. What this record cites is copied into `probes/`, `harness/` and
  `results/` here. Left there alone: `wt_mut/` and `wt_refuse/`, two copies
  of the worktree of 53 MB each, the logs of the gate and the routed runs,
  and `harness/libgcstamp.dylib`, built from `gcstamp.c`.
- `prototyper_notes.txt` is the prototyper's own notes, copied to
  `probes/prototyper_notes.txt` here.
- `review_wt/` is the reviewer's worktree, detached at `a33e5ae1` and clean.
  `review/` holds its probes, outputs and notes, with two copies of the
  tree, `mut_wt/` and `refuse_wt/`.
- `fix/` holds the fixer's four mutated copies and its outputs.
- `landing/` holds the output of the gate and of the examples at the code
  commit.
- The copied scripts keep the absolute paths of that scratch.

`../Redstone.jl-worktrees/pooled_snapshots/` holds two worktrees of step 2,
which is pushed. They are another unit's and were left as found.
