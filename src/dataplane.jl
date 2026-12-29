# The data plane (§10.7, §11, §11.1, §11.2, §11.8, §13.2). It holds the writers with
# their staging cells and accounts, the diagnostic channel and the framework status,
# and snapshot publication with the log. The roster lives in roster.jl, the device
# tasks in devices.jl, the trace in trace.jl, the pacer in control.jl and the kinds
# in diagnostics.jl. `stage!`, `drain!`, `publish!` and `latest` live in sim.jl.

const CELL_EMPTY = 0x00
const CELL_PENDING = 0x01
const CELL_BUSY = 0x02

# --- the diagnostic channel (§11.8, §13.2, Appendix C) -------------------------

# Design: §11.8, Appendix C.
"""The closed set of kinds the diagnostic channel carries, each under its count's name."""
const KINDS = (malformed = MalformedDatum, out_of_claim = OutOfClaimEntry,
               claimed_face = ClaimedFaceEntry, type_mismatch = EntryTypeMismatch,
               chattering = ChatteringBudget, firing = FiringBudget, step_floor = StepFloor,
               nonfinite_partial = NonfinitePartial,
               reanchor = DebtReanchor, unbounded = UnboundedRun, thread_budget = ThreadBudget,
               crash = DeviceCrash, hook_failure = DeviceHookFailure,
               unavailable = DeviceUnavailable,
               join_timeout = DeviceJoinTimeout,
               replay_discarded = ReplayDiscardedStaging, empty_greedy = EmptyGreedyClaim,
               log_memory = LogMemory)

"""The closed set as a union, what a ring holds and `report_cell!` admits."""
const DiagValue = Union{values(KINDS)...}

"""The per-kind counts of nothing reported."""
const NO_COUNTS = map(Returns(0), KINDS)

# Design: §11.8.
"""The per-kind counts, of a batch's suppressed diagnostics or of a loop's totals, as bits."""
const KindCounts = typeof(NO_COUNTS)

_bump(counts::KindCounts, kind::Type) = map((counted, n) -> n + (counted === kind), KINDS, counts)

# Design: §11.8.
"""The ring's capacity, past which it takes the first diagnostic of each kind alone."""
const DIAG_RING = 16

# Design: §11.8.
# Immutable, since the CAS handoff needs value semantics. An append builds a new
# batch, and a drained batch is never written again.
"""
One step's ring of diagnostics, bounded by `report_cell!`, and the per-kind counts
of what the ring could not hold.
"""
struct DiagBatch
    ring::Vector{DiagValue}
    suppressed::KindCounts
end

# Design: §11.8.
"""The shared empty batch the drain swaps in, and a quiet step gets back."""
const EMPTY_DIAG = DiagBatch(DiagValue[], NO_COUNTS)

# Design: §11.8, §12.2, §12.4, D-138, D-317.
# No lock, since `report_cell!` appends by CAS for every writer. The heartbeat
# is never reset after `attach!`, and its initial `0.0` reads stale until the
# first beat.
"""One writer's diagnostic cell, its pending batch beside its heartbeat."""
mutable struct DiagCell
    @atomic batch::DiagBatch
    @atomic heartbeat::Float64
end
DiagCell(batch::DiagBatch) = DiagCell(batch, 0.0)

# Design: §11.8, D-568.
# A CAS, since the drain swaps the batch out from another task. A failed
# replace means the batch was taken, so the retry appends to the fresh one.
function report_cell!(cell::DiagCell, occurrence::DiagValue)
    while true
        current = @atomic cell.batch
        kept = length(current.ring) < DIAG_RING ||
               !any(earlier -> typeof(earlier) === typeof(occurrence), current.ring)
        next = kept ?
            DiagBatch(push!(copy(current.ring), occurrence), current.suppressed) :
            DiagBatch(current.ring, _bump(current.suppressed, typeof(occurrence)))
        (; success) = @atomicreplace cell.batch current => next
        success && return nothing
    end
end

# Design: §11.8.
# Always a swap, never a load first, so no load-only path goes untested on
# healthy runs. A quiet step allocates nothing.
_take!(cell::DiagCell) = @atomicswap cell.batch = EMPTY_DIAG

# Design: §11.6, §11.8, §12.2, D-539.
# Called by every handle primitive a loop pass touches (see `running`). The
# safepoint lets a collection past a loop that polls without allocating.
_beat!(cell::DiagCell) = (GC.safepoint(); @atomic :release cell.heartbeat = time(); nothing)
_heartbeat(cell::DiagCell) = @atomic :acquire cell.heartbeat

# Design: §11.8.
"""The shared empty delta, one object for every quiet writer's `recent`."""
const EMPTY_RECENT = DiagValue[]

# Design: §11.8, §12.2, Appendix B, D-193.
"""
    WriterStatus

The status record of one writer, as one [snapshot](@ref g-snapshot) publishes
it.

A snapshot's [framework status](@ref g-framework-status) holds one record per
writer. The writers are each [rostered](@ref g-roster) [device](@ref g-device)
in attachment order, then the [harness writer](@ref g-harness-writer), then the
loop.
[`incumbent_status`](@ref) returns the record of the writer behind a
[`PortView`](@ref), and [`orphaned`](@ref) and [`stale`](@ref) read it. A record
holds these fields.

- `who`: the writer's name, as a port view's `incumbent` holds it.
- `recent`: the diagnostics kept of those the writer reported since the previous
  [step](@ref g-step)'s start, carried by this snapshot alone.
- `suppressed`: the counts by [kind](@ref g-kind) of those that were not kept.
- `totals`: the counts by kind since the run opened, which never decrease within
  it.
- `heartbeat`: a rostered device's [heartbeat](@ref g-heartbeat), in seconds as
  `time()` gives them.
- `task_state`: the state of a rostered device's task, `:none`, `:running` or
  `:done`.

A [diagnostic cell](@ref g-diagnostic-cell) keeps the first 16 diagnostics of a
step, then only the first of each kind it lacks. The loop's record folds two
cells.

A rostered device's `who` is its roster label, such as `"device 1 (Pad)"`. The
harness writer's is `"harness"`, and the loop's is `"loop"`.

`task_state` is `:none` outside `run!`. Inside one it is `:running` while the
task lives, and `:done` once it has ended or when the device has no live task of
its own. The harness writer and the loop have no task
of their own, so their records hold `nothing` in `heartbeat` and `task_state`.
"""
struct WriterStatus
    who::String
    recent::Vector{DiagValue}
    suppressed::KindCounts
    totals::KindCounts
    heartbeat::Union{Nothing,Float64}
    task_state::Union{Nothing,Symbol}
end

# Design: §10.7, D-269, D-588.
# Isbits, so the copy is the read. The copy off a live `Pacer` is control.jl's.
"""The pacer's record in the published framework status, in seconds where timed."""
struct PacerStatus
    pace::Float64
    debt::Float64
    peak_debt::Float64
    overruns::Int
    reanchors::Int
    forgiven::Float64
    waits::Int
    waited::Float64
    oversleeps::Int     # the waits whose sleep ended past the deadline
    overslept::Float64  # how far past it, summed
end
PacerStatus(::Nothing) = PacerStatus(Inf, 0.0, 0.0, 0, 0, 0.0, 0, 0.0, 0, 0.0)

# Design: §10.7, §11.2, §11.8, D-540.
# `writers` is its snapshot's own and rewritten with it. A `recent` vector the
# account has released is never written again, so copies share the records.
"""The published framework status, a record per writer in drain order and the pacer's."""
struct FrameworkStatus
    writers::Vector{WriterStatus}
    pacer::PacerStatus
end

# Design: §12.2.
"""The staleness threshold, in seconds of wall clock."""
const STALE_S = 2.0

# Design: §12.2.
"""
    stale(record::WriterStatus; now::Float64 = time()) -> Bool

Return `true` when the record's [device](@ref g-device)
[heartbeat](@ref g-heartbeat) lags the wall clock by more than two seconds.

The threshold is deliberately loose, so a device that returns to its handle
within two seconds between blocking reads is not stale. A device parked longer
reads stale, which is advisory and stops nothing. A device that has not beaten
since attach reads stale at any wall-clock `now`, since its heartbeat holds
`0.0`. The records of the
[harness writer](@ref g-harness-writer) and of the loop have no heartbeat to
judge, and return `false`.

See [`orphaned`](@ref) for a device whose task has ended, and
[`incumbent_status`](@ref) for the record a GUI device reads.

# Keywords

- `now`: the wall-clock time the heartbeat is judged against, in seconds as
  `time()` gives them.
"""
stale(record::WriterStatus; now::Float64 = time()) =
    record.heartbeat !== nothing && now - record.heartbeat > STALE_S

# The wrapper catches every non-interrupt throw, so a device task never fails.
_task_state(task::Task) = istaskdone(task) ? :done : :running

_port_type(::CellAddr{P,K}) where {P,K} = P

# Design: §11.5, D-543.
# The trace's decode reads its values' types here too, so a writer and the
# bytes it recorded cannot disagree.
"""Each face's declared root-input type, by position."""
_face_types(layout::Layout, faces::Vector{Symbol}) =
    Any[_port_type(layout.addr[("", f)]) for f in faces]

# Design: §11.4.
# It holds the blocks, since a dynamic call boxes a `SignalTable` argument, and only
# those `P` lies in (see `_input_port`), so its type is the same across models.
"""One root input's cell address beside the blocks it writes."""
struct InputPort{P,K,ST<:SignalTable}
    addr::CellAddr{P,K}
    table::ST
end
_input_port(addr::CellAddr{P}, table::SignalTable) where {P} =
    InputPort(addr, SignalTable(NamedTuple{Tuple(_cell_key(L) for L in leaf_eltypes(P))}(table.blocks)))

_write_input!(port::InputPort{P}, value::Base.RefValue{P}) where {P} =
    scatter_cell!(port.table, port.addr, value[])

# Design: §11.4, D-558.
"""One writer's staged values and the marks of the faces staged, by position."""
struct Batch
    staged::Vector{Any}        # position → a `Base.RefValue` of the root input's declared type
    touched::Vector{Bool}
end
Batch(types::Vector{Any}) = Batch(Any[Base.RefValue{P}() for P in types], fill(false, length(types)))

# Design: §11.1, §11.3, §11.4, §11.8, §12.2, D-193, D-545.
# While the word is busy its holder alone touches `pending`, which an empty word leaves
# with no mark (see `_take_batch!`). What follows it is the loop's task's alone.
"""
A rostered device, the harness writer or the loop, as a writer, with its write surface,
its staging cell and diagnostic cell, and what the loop took from the two.
"""
mutable struct Writer
    const who::String              # the name every status, trace and message gives it
    const is_device::Bool          # it has a heartbeat, and a task inside a run
    const diag::DiagCell
    const faces::Vector{Symbol}    # position → face name: the schema
    const types::Vector{Any}       # position → the root input's declared type
    const sizes::Vector{Int}       # position → that type's bytes
    const ports::Vector{Any}       # position → the root input's `InputPort`
    @atomic word::UInt8            # CELL_EMPTY, CELL_PENDING or CELL_BUSY
    pending::Batch                 # the batch stagers fill
    taken::Batch                   # the batch the loop took last
    recent::Vector{DiagValue}      # the delta the next publication takes, and its counts
    suppressed::KindCounts
    totals::KindCounts
    task::Union{Nothing,Task}      # the device's, inside a run
end

# Design: §11.4, D-558.
# A step reaches `_write_input!` by a dynamic call, so each type's compile is paid here.
"""`who`'s writer over `faces`, a surface of `executor`'s root inputs, reporting into `diag`."""
function Writer(executor::Executor, who::String, faces::Vector{Symbol},
                diag::DiagCell = DiagCell(EMPTY_DIAG); is_device::Bool = false)
    layout = executor.act.layout
    types = _face_types(layout, faces)
    ports = Any[_input_port(layout.addr[("", f)], executor.table) for f in faces]
    for (port_type, P) in unique(zip(map(typeof, ports), types))
        precompile(_write_input!, (port_type, Base.RefValue{P}))
    end
    Writer(who, is_device, diag, faces, types, Int[sizeof(P) for P in types], ports, CELL_EMPTY,
           Batch(types), Batch(types), EMPTY_RECENT, NO_COUNTS, NO_COUNTS, nothing)
end

# Design: §11.4, §11.8, §12.6.
# The diagnostic cell is not touched, since what a writer reports while stopped waits
# for the first step's drain.
"""Clear `writer`'s account and empty its staging cell, for a door."""
function _reset!(writer::Writer)
    writer.recent, writer.suppressed, writer.totals = EMPTY_RECENT, NO_COUNTS, NO_COUNTS
    _take_batch!(writer, true)
    nothing
end

# Design: §11.8.
"""Fold what `cell` holds into `writer`'s account."""
function _fold!(writer::Writer, cell::DiagCell = writer.diag)
    batch = _take!(cell)
    batch === EMPTY_DIAG && return nothing
    counts = batch.suppressed
    for occurrence in batch.ring
        counts = _bump(counts, typeof(occurrence))
    end
    writer.recent = writer.recent === EMPTY_RECENT ? copy(batch.ring) :
                                                     append!(writer.recent, batch.ring)
    writer.suppressed = map(+, writer.suppressed, batch.suppressed)
    writer.totals = map(+, writer.totals, counts)
    nothing
end

# Design: §11.8, §12.2.
# The status takes the pending vector and the account re-arms the shared empty,
# so the taken vector is never written again.
"""`writer`'s status record, its delta taken, a device with no task reading `taskless`."""
function _writer_status!(writer::Writer, taskless::Symbol)
    task = writer.task
    status = WriterStatus(writer.who, writer.recent, writer.suppressed, writer.totals,
                          writer.is_device ? _heartbeat(writer.diag) : nothing,
                          !writer.is_device ? nothing : task === nothing ? taskless : _task_state(task))
    writer.recent, writer.suppressed = EMPTY_RECENT, NO_COUNTS
    status
end

# Design: §11.1, §11.4, D-545.
# A busy span, here and in `_merge_batch!`, holds no call into Julia code, allocation,
# yield or safepoint, so an ordinary interrupt cannot land in it. A forced one can, and
# leaves the word busy for good. Only the loop inside a step passes `waits = false`.
"""
Swap the pending batch into `writer.taken`, or return `false` with nothing pending, a stage
in flight waited out under `waits` and else counted as nothing.
"""
function _take_batch!(writer::Writer, waits::Bool)
    fill!(writer.taken.touched, false)
    while !(@atomicreplace :acquire :monotonic writer.word CELL_PENDING => CELL_BUSY).success
        waits && (@atomic :monotonic writer.word) != CELL_EMPTY || return false
        yield()
    end
    writer.pending, writer.taken = writer.taken, writer.pending
    @atomic :release writer.word = CELL_EMPTY
    true
end

# Design: §11.3, D-498, D-536.
# A roster change and a door that opens a run hold it whole, and the harness
# `stage!` from reading the writer to merging (see `reclaim!`). Device staging
# takes it per lookup, through `face_incumbent`. The loop never does.
"""The exclusivity index from face to claiming device, beside the roster's lock."""
mutable struct ClaimIndex
    const lock::ReentrantLock
    incumbents::Dict{Symbol,String}
end
ClaimIndex() = ClaimIndex(ReentrantLock(), Dict{Symbol,String}())

"""One face's incumbent, or `nothing`."""
face_incumbent(index::ClaimIndex, face::Symbol) =
    @lock index.lock get(index.incumbents, face, nothing)

# Design: §11.4, §11.6, §12.7, D-104, D-546, D-558.
"""Stage `writes` into `writer`'s cell, or record or throw what a finding requires."""
function stage_writes!(writer::Writer, writes::Tuple{Vararg{Pair}}, claimed_by::ClaimIndex, layout)
    isempty(writes) && return nothing
    positions = _typed_positions(writer.faces, writer.types, writes)
    all(>(0), positions) ? _merge_batch!(writer, positions, writes) :
                           _stage_findings!(writer, writes, claimed_by, layout)
    nothing
end

@generated function _typed_positions(faces::Vector{Symbol}, types::Vector{Any}, writes::Tuple)
    positions = Expr(:tuple)
    for i in 1:fieldcount(writes)
        push!(positions.args, :(_typed_position(faces, types, writes[$i].first,
                                                $(fieldtype(fieldtype(writes, i), 2)))))
    end
    Expr(:block, Expr(:meta, :inline), positions)
end

"""The position of `key`'s face, or 0 off the surface or for a `value_type` not its face's."""
function _typed_position(faces::Vector{Symbol}, types::Vector{Any}, key, value_type::Type)
    position = something(findfirst(==(Symbol(key)), faces), 0)
    position > 0 && types[position] === value_type ? position : 0
end

# Design: §11.3, §11.4, §11.8, Appendix C, D-044, D-492, D-494, D-498, D-546.
# The harness writer alone reads `layout`. Its caller holds the roster's lock, so a
# root input off its surface has an incumbent in the index.
"""
Stage each standing entry of `writes`, throwing every `ArgumentInvalid` together
before it reports the other findings.
"""
@noinline function _stage_findings!(writer::Writer, @nospecialize(writes::Tuple),
                                    claimed_by::ClaimIndex, layout)
    positions, standing = Int[], Pair[]
    findings = Diagnostic[]
    for write in writes
        (key, value) = write
        face = Symbol(key)::Symbol
        face_position = findfirst(==(face), writer.faces)
        if face_position === nothing && writer.is_device
            push!(findings, OutOfClaimEntry(face, value, writer.faces,
                                            face_incumbent(claimed_by, face)))
            continue
        elseif face_position === nothing && !any(r -> first(r) === face, layout.root_inputs)
            root_faces = Symbol[f for (f, _) in layout.root_inputs]
            push!(findings, ArgumentInvalid(call = :stage!, reason = :unknown_root_input,
                argument = face, value = value, related = root_faces, text =
                "`stage!` writes root inputs, and `$face` is no root input face — the root's " *
                "inputs are $(_namelist(root_faces)); nothing of the call is staged (§11.4)"))
            continue
        end
        # A harness face off the surface is a root input still, and its value is
        # checked against the declared type before the roster is read (D-494).
        declared = face_position === nothing ? _port_type(layout.addr[("", face)]) :
                                               writer.types[face_position]
        if fieldtype(typeof(write), 2) !== declared    # `_typed_position`'s comparison
            push!(findings, writer.is_device ? EntryTypeMismatch(face, value, declared) :
                ArgumentInvalid(call = :stage!, reason = :type_mismatch, argument = face,
                    value = value, related = declared, text =
                    "`stage!` writes root input `$face`, declared $declared, and the value is " *
                    "$(repr(value))::$(typeof(value))$(_staging_remedy(declared, value)); " *
                    "nothing of the call is staged (§11.4)"))
            continue
        end
        if face_position === nothing    # a root input off the surface: a rostered device claims it
            push!(findings, ClaimedFaceEntry(face, claimed_by.incumbents[face], value))
            continue
        end
        push!(positions, face_position)
        push!(standing, face => value)
    end
    any(d -> d isa ArgumentInvalid, findings) &&
        refuse(Diagnostic[d for d in findings if d isa ArgumentInvalid])
    foreach(d -> report_cell!(writer.diag, d), findings)
    isempty(standing) || _merge_batch!(writer, Tuple(positions), Tuple(standing))
    nothing
end

# Design: §11.1, §11.4, D-104, D-545, D-558.
"""Write each value of `writes` at its position into the pending batch, the newest winning."""
function _merge_batch!(writer::Writer, positions::Tuple{Vararg{Int}}, writes::Tuple)
    while true
        state = @atomic :monotonic writer.word
        state != CELL_BUSY &&
            (@atomicreplace :acquire :monotonic writer.word state => CELL_BUSY).success && break
        yield()
    end
    _store_values!(writer.pending, positions, writes)
    @atomic :release writer.word = CELL_PENDING
    nothing
end

# Inlined, since a call could be a safepoint (see `_take_batch!`).
@generated function _store_values!(batch::Batch, positions::Tuple, writes::Tuple)
    statements = Expr(:block, Expr(:meta, :inline))
    for i in 1:fieldcount(writes)
        P = fieldtype(fieldtype(writes, i), 2)
        push!(statements.args,
              :((batch.staged[positions[$i]]::Base.RefValue{$P})[] = writes[$i].second),
              :(batch.touched[positions[$i]] = true))
    end
    push!(statements.args, :nothing)
    statements
end

# --- publication (§11.2) -------------------------------------------------------

# Design: §11.2, §11.8, §12.3, Appendix B, D-489, D-540.
# A read by hand resolves against `build`, whose activation lookup takes the
# build's lock. The nominal activation it reads never changes. The loop writes
# a pooled snapshot only while nothing names it (see `_hold!`).
"""
    Snapshot

The publication of one settled [boundary](@ref g-boundary), with its
[signal table](@ref g-signal-table), its time and its counters.

A [snapshot](@ref g-snapshot) holds the whole signal table at its boundary,
[root inputs](@ref g-root-input) included, and no state.

A [device](@ref g-device)'s handle owns one snapshot. Its [`latest`](@ref) and
[`wait_next_snapshot`](@ref) copy the newest publication into it and return it,
so the snapshot a device holds is the same object at every call and changes at
the handle's next one. A snapshot from `latest(sim)` or from `copy(snapshot)` is
never written again, and a reader on any task may hold it for as long as it
likes.

Read a root input or an output off a snapshot with `signal(snapshot, path, leaf)`,
a method of [`signal`](@ref) addressed exactly as the live table. Evaluate a
[selector](@ref g-selector), a [read set](@ref g-read-set) or a
[tap set](@ref g-taps) on it with [`gather`](@ref).

A snapshot holds these fields, beside the table that `signal` reads. User code
reads them and never assigns them.

- `t`: the boundary time.
- `boundary`: the boundary ordinal, counting the trajectory's published
  boundaries from `0` at [boundary zero](@ref g-boundary-zero).
- `status`: the [framework status](@ref g-framework-status), with one
  [`WriterStatus`](@ref) per writer in `status.writers` and the pacer's record
  in `status.pacer`.
"""
mutable struct Snapshot{ST<:SignalTable}
    t::Float64
    boundary::Int     # the trajectory's published-boundary ordinal (§12.3, D-230); boundary zero = 0
    counter::Int      # the boundary counter once this publication completes (§12.3), never reset; 0 for none
    const table::ST
    const build::Build      # the build it was published from, its addressing, shared, never copied (D-489)
    status::FrameworkStatus # its `writers` vector is the snapshot's own, rewritten in place
end

# Design: §11.2, §11.8, D-540.
# The status's records are shared (see `FrameworkStatus`).
"""
    copy(snapshot::Snapshot) -> Snapshot

Return a [snapshot](@ref g-snapshot) of the same [boundary](@ref g-boundary)
that nothing writes again.

A [device](@ref g-device)'s handle rewrites its one snapshot at each
[`latest`](@ref) or [`wait_next_snapshot`](@ref). Copy it to keep a boundary
past the next of those calls, or to hand it to another task. The copy holds a
signal table of its own and the same time, counters and
[framework status](@ref g-framework-status).
"""
Base.copy(snapshot::Snapshot) =
    Snapshot(snapshot.t, snapshot.boundary, snapshot.counter,
             capture_table(snapshot.table), snapshot.build,
             FrameworkStatus(copy(snapshot.status.writers), snapshot.status.pacer))

# Design: §11.2, §11.8, §12.3, D-540.
# A take copies through it. The writers vector grows only where the roster did.
"""Copy `source`'s publication into `snapshot`'s own table and status, and return `snapshot`."""
function capture_snapshot!(snapshot::Snapshot{ST}, source::Snapshot{ST}) where {ST}
    snapshot.t, snapshot.boundary = source.t, source.boundary
    capture_table!(snapshot.table, source.table)
    writers = snapshot.status.writers
    copyto!(resize!(writers, length(source.status.writers)), source.status.writers)
    snapshot.status = FrameworkStatus(writers, source.status.pacer)
    snapshot.counter = source.counter   # last, so a throw above never makes a later take skip its copy
    snapshot
end

# Design: §11.2, §14.4, D-437, D-440, D-488, D-489, D-511, D-516, D-540.
"""
    signal(snapshot::Snapshot, path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> Any

Return a [signal](@ref g-signal)'s value in the [snapshot](@ref g-snapshot)'s
[signal table](@ref g-signal-table), as published at its
[boundary](@ref g-boundary).

A snapshot carries the whole signal table, [root inputs](@ref g-root-input)
included. Address a signal exactly as in the live table, by its
[component](@ref g-component)'s path and a [leaf address](@ref g-leaf-address)
that starts with the name of an output or an input there. The name of an input
reads the [cell](@ref g-cell) that feeds it, a root input or the feeding
component's [port](@ref g-port). Leave the name out to read a
[bare](@ref g-bare-contract) port, the port `y`. An [assembly](@ref g-assembly)'s
own path addresses its output and input [faces](@ref g-face). The empty path
addresses the root inputs and the outputs the root exports, or a
[primitive](@ref g-primitive) root's own ports. For several values in one call,
see [`gather`](@ref).

The read is safe from any task, a running simulation's included, on a snapshot
from [`latest`](@ref) on the simulation or from `copy`. A
[device](@ref g-device)'s own snapshot is read on the task that takes it, since
the handle's next take rewrites it.

A path naming no component is refused as `PathResolution`, and any other
miss as `ReadResolution`, as on the live table.

A snapshot carries no state, only ports. For a signal's live value, see
`signal(sim, path, leaf)` and `signal(model, path, leaf)`, and for snapshots
themselves, [`latest`](@ref).
"""
function signal(snapshot::Snapshot, path::AbstractString, leaf::Union{Symbol,AbstractString} = "")
    addr = _port_addr(snapshot.build, String(path), Symbol(leaf))
    addr === nothing ? gather(snapshot, ReadSelector(:signal, String(path), _authored_leaf(leaf))) :
                       gather_cell(snapshot.table, addr)
end

# Design: §9.8, §11.2.
# The resolver makes about 3 kB of garbage a call, whose collections would pause
# a paced loop once a device reads a signal at every boundary.
"""The address of the whole port `name` at `path`, an output before an input, or `nothing`."""
function _port_addr(build::Build, path::String, name::Symbol)
    (; decls, layout) = activation(build, Float64)
    ci = _component_index(build.structure, path)
    name === Symbol("") && ci !== nothing && decls[ci].outs.bare && (name = only(decls[ci].outs.names))
    addr = get(layout.addr, (path, name), nothing)
    addr === nothing ? get(layout.addr, terminal_producer(build.structure, (path, name)), nothing) : addr
end

# Design: §11.2, §14.4, §14.10, D-406, D-488, D-490, D-540.
# The `Taps` method lives in linearize.jl, where `Taps` is defined.
"""
    gather(snapshot::Snapshot, selector) -> Any
    gather(snapshot::Snapshot, read_set::Reads) -> NamedTuple
    gather(snapshot::Snapshot, tap_set::Taps) -> NamedTuple

Evaluate a [selector](@ref g-selector), or each selector of a
[read set](@ref g-read-set), on the [snapshot](@ref g-snapshot)'s
[signal table](@ref g-signal-table).

A selector returns its value, and a read set a `NamedTuple` labeled as
[`reads`](@ref) labels it, a read set mounted with [`at`](@ref) resolving below
its prefix. The addresses mean what they mean on a live model. The read is safe
from any task on a snapshot nothing writes again, as [`signal`](@ref) says.

A snapshot carries no [stores](@ref g-store), so [`get_state`](@ref),
[`get_deriv`](@ref) and [`get_mode`](@ref) are refused as `ReadResolution`, as
is any other selector that does not resolve. A mode reaches the log only
through an output port that returns it. A
path naming no [component](@ref g-component) is refused as `PathResolution`. A
lone selector's refusal is thrown alone, and a read set's are collected into one
throw. A [tap set](@ref g-taps) is evaluated list by list as on a model, so
the `get_state` selectors of its `x` list are refused. For one value by path,
use [`signal`](@ref).
"""
gather(snapshot::Snapshot, selector::ReadSelector) =
    gather_selector(selector, snapshot.build, Float64, :table, snapshot.table)
gather(snapshot::Snapshot, read_set::Reads) =
    gather_read_set(read_set, snapshot.build, Float64, :table, snapshot.table)
gather(::Snapshot, @nospecialize(other)) = _not_a_read_set(other)

# Design: §11.2, §14.4.
"""
A binding's reader, its labels `L` and its entries typed, so that a device's
loop gathers without allocating.
"""
struct BindingReader{L,E<:Tuple{Vararg{CellRead}}}
    entries::E
end
BindingReader{L}(entries::E) where {L,E<:Tuple} = BindingReader{L,E}(entries)
BindingReader(reader::Reader{Float64}) = BindingReader{Tuple(reader.labels)}(Tuple(reader.entries))

# Never a `map`, which allocates past 32 labels (code_rules.md, "Source").
"""The labeled `NamedTuple` a binding's `reader` gathers from `snapshot`."""
@inline gather_reads(reader::BindingReader{L}, snapshot::Snapshot) where {L} =
    NamedTuple{L}(_read_entries(reader.entries, snapshot.table))
@generated _read_entries(entries::Tuple, table::SignalTable) =
    _unrolled_tuple(i -> :(_read(entries[$i], table)), fieldcount(entries))

# Design: §11.2, D-537.
# Its own object, apart from the plane's non-atomic fields, so the wait-free
# exchange shares no struct with loop-owned mutable state.
"""The `@atomic latest` snapshot reference, stored at publication."""
mutable struct Published{ST<:SignalTable}
    @atomic latest::Union{Nothing,Snapshot{ST}}
end

# Design: §11.2, D-540.
"""One reader's hazard slot, the pooled snapshot its take is copying or `nothing`."""
mutable struct HazardSlot{ST<:SignalTable}
    @atomic held::Union{Nothing,Snapshot{ST}}
end

# Design: §11.2, D-540.
# The store and the reload stay sequentially consistent, as `_install!`'s store
# and scan do. A weaker order passes every test that runs on one task.
"""
Name the snapshot `latest` holds in `hazard` and return it, or `nothing` before
any publication, starting from `snapshot`, a value `latest` held.
"""
function _hold!(hazard::HazardSlot{ST}, published::Published{ST},
                snapshot::Union{Nothing,Snapshot{ST}} = @atomic :acquire published.latest) where {ST}
    while snapshot !== nothing
        @atomic :sequentially_consistent hazard.held = snapshot
        current = @atomic :sequentially_consistent published.latest
        current === snapshot && return snapshot
        snapshot = current
    end
    nothing
end

# Design: §11.2, §11.6, §12.3, D-540.
# The release orders the copy's reads before the loop's next write of the
# snapshot, which a later scan's load acquires.
"""
Copy the newest publication into `snapshot` through `hazard`, skipping the copy
when `snapshot` holds it already, and return `snapshot`, or `nothing` before any.
"""
function take_snapshot!(snapshot::Snapshot{ST}, hazard::HazardSlot{ST},
                        published::Published{ST}) where {ST}
    pooled = _hold!(hazard, published)
    pooled === nothing && return nothing
    pooled.counter == snapshot.counter || capture_snapshot!(snapshot, pooled)
    @atomic :release hazard.held = nothing
    snapshot
end

# --- the log (§11.2) -----------------------------------------------------------

# Design: §11.2.
"""One retained boundary's stamps: its time and its ordinal."""
struct LogStamp
    t::Float64
    boundary::Int
end

# Design: §11.2, §11.8.
# Bits alone, so the row maps. `recent` and `suppressed` ride in the log's heap
# table, on the slots whose drain took a diagnostic.
"""One writer's record at one retained boundary, `heartbeat` `NaN` for none and `task_state` a code."""
struct WriterRow
    totals::KindCounts
    heartbeat::Float64
    task_state::UInt8      # 0 for `nothing`, else the index in `TASK_STATES`
end

const TASK_STATES = (:none, :running, :done)
_task_code(::Nothing) = 0x00
_task_code(task_state::Symbol) = UInt8(something(findfirst(==(task_state), TASK_STATES)))
_decoded_task_state(code::UInt8) = code == 0x00 ? nothing : TASK_STATES[code]

# Design: §11.2, §11.8.
# Every array has the slot as its last index. An array of a part the run does
# not log has no rows, and maps nothing.
"""A run of slots of the log's storage: the stamps, the kept cells per leaf eltype and the status."""
struct LogPage{C<:NamedTuple}
    stamps::Vector{LogStamp}
    cells::C                        # per leaf eltype, a `Matrix`, kept leaves × slots
    pacer::Vector{PacerStatus}
    writers::Matrix{WriterRow}      # writers × slots
end

"""The bytes one page of the log reserves under `log_max = Inf`."""
const LOG_PAGE_BYTES = 64 * 2^20

"""The bytes the process's logs and traces hold mapped."""
const LOG_MAPPED = Threads.Atomic{Int}(0)

"""The mark a door's collection sets to `LOG_MAPPED`, lowered to it whenever the count falls below."""
const LOG_KEPT = Threads.Atomic{Int}(0)

"""Set by an exit hook, after which no log's or trace's storage is unmapped."""
const LOG_EXITING = Ref(false)

# Design: §11.2.
# At exit Julia runs every finalizer while a loop on another thread may still
# write its log or its trace, so an unmapping then would crash the process.
_keep_logs_mapped() = (LOG_EXITING[] = true; nothing)

# Design: §9.8, §11.2, D-543.
# Mapped outside the collector's accounting, and private. An empty array maps
# nothing. Only the collector unmaps, so a reader holding a log never meets
# unmapped memory. The counts fall in a finalizer, which may not lock.
"""A zeroed array of `dims` mapped for a log or a trace."""
function _reserved(::Type{A}, dims::Dims) where {A<:Array}
    n_elements = *(dims...)   # never `prod`, which a package's `mapreduce` method would invalidate
    n_elements == 0 && return A(undef, dims)
    # `elsize`, since an array's stride passes `sizeof` for a real of 3, 5, 6 or 7 bytes
    _mapped(A, dims, n_elements * Base.elsize(A))   # a log's size bounded by `RunLog`'s checks
end

# The mark follows the count down, so a log freed elsewhere never delays a door's collection.
_count_unmapped(bytes::Int) =
    (Threads.atomic_min!(LOG_KEPT, Threads.atomic_sub!(LOG_MAPPED, bytes) - bytes); nothing)

# Each branch raises the count after the mapping and before the finalizer that
# lowers it, so a refusal leaves it as it was and an interrupt between them high.
@static if Sys.iswindows()
    # `Mmap`'s own finalizer unmaps, at exit too, so a run on another thread
    # when the process exits is not covered here.
    function _mapped(::Type{A}, dims::Tuple, bytes::Int) where {A<:Array}
        array = try
            Mmap.mmap(A, dims; shared = false)
        catch err
            # Julia 1.14's `Mmap` throws an `IOError` for a mapping the system refuses
            err isa Base.IOError ? throw(OutOfMemoryError()) : rethrow()
        end
        Threads.atomic_add!(LOG_MAPPED, bytes)
        finalizer(_ -> _count_unmapped(bytes), array.ref.mem)
        array
    end
else
    function _mapped(::Type{A}, dims::Tuple, bytes::Int) where {A<:Array}
        address = ccall(:jl_mmap, Ptr{Cvoid}, (Ptr{Cvoid}, Csize_t, Cint, Cint, RawFD, Int64),
                        C_NULL, bytes, Mmap.PROT_READ | Mmap.PROT_WRITE,
                        Mmap.MAP_PRIVATE | Mmap.MAP_ANONYMOUS, Base.INVALID_OS_HANDLE, 0)
        systemerror("memory mapping failed", reinterpret(Int, address) == -1)
        Threads.atomic_add!(LOG_MAPPED, bytes)
        array = unsafe_wrap(A, Ptr{eltype(A)}(address), dims)
        finalizer(array.ref.mem) do _
            _count_unmapped(bytes)
            LOG_EXITING[] || ccall(:munmap, Cint, (Ptr{Cvoid}, Csize_t), address, bytes)
            nothing
        end
        array
    end
end

# Design: §11.2, §11.8, D-137.
# The `q`-th boundary on `log_every` goes to slot `mod(q, log_max + 1) + 2`. The stride
# is `log_every` times a power of two and the modulus is odd, so no two retained
# boundaries share a slot, and a doubled stride writes over the ones it dropped first.
"""
The run's log in storage it owns: a ring of slots from the second on for the
retained boundaries, and the first slot for a newest boundary no retention holds.
"""
mutable struct RunLog{C<:NamedTuple,R<:NamedTuple}
    const signals::Bool
    const status::Bool
    const ranges::R                     # per leaf eltype, the sorted ranges of the live block it keeps
    const labels::Vector{Symbol}        # a selection's labels, a refusal's candidates
    const names::Vector{String}         # the writers, in drain order, fixed at the door
    const log_every::Int
    const log_max::Int                  # even, the most retained past the first endpoint
    const per_page::Int
    const slot_bytes::Int
    const pages::Vector{LogPage{C}}
    const noisy::Dict{Int,Vector{Tuple{Vector{DiagValue},KindCounts}}}   # by slot
    stride::Int                         # log_every · 2^generation
    filled::Int                         # the ring's slots written, a prefix of it
    first_boundary::Int                 # the first endpoint's ordinal
    last::Int                           # the newest boundary's slot; 0 before any publication
end

# Design: §11.2.
"""The log's cell storage per leaf eltype, `rows` kept leaves by `slots`."""
@generated _cell_pages(ranges::NamedTuple{K}, blocks::NamedTuple{K}, slots::Int) where {K} =
    _unrolled_tuple(i -> :(_reserved(Matrix{eltype(fieldtype(typeof(blocks), $i))},
                                     (sum(length, getfield(ranges, $i); init = 0), slots))),
                    length(K)) |> e -> :(NamedTuple{$K}($e))

# Design: §9.8, §11.2.
# The bytes a slot costs, the stamps and both parts. Exact, since every row is bits.
function _slot_bytes(signals::Bool, status::Bool, ranges::NamedTuple, blocks::NamedTuple,
                     n_writers::Int)
    bytes = sizeof(LogStamp)
    if signals
        for (kept, block) in zip(values(ranges), values(blocks))
            bytes += Base.elsize(typeof(block))::Int * sum(length, kept; init = 0)::Int
        end
    end
    status ? bytes + sizeof(PacerStatus) + n_writers * sizeof(WriterRow) : bytes
end

# Design: §9.8, §11.2, D-137.
# `Inf` arrives as `typemax(Int)`, a bound no run meets.
"""
A run's log over `table`, `ranges` the cells it keeps, with no storage yet, or
throw the `OverflowError` of a reservation whose size no `Int` holds.
"""
function RunLog(signals::Bool, status::Bool, ranges::NamedTuple, labels::Vector{Symbol},
                names::Vector{String}, log_every::Int, log_max::Int, table::SignalTable)
    slot_bytes = _slot_bytes(signals, status, ranges, table.blocks, length(names))
    per_page = log_max == typemax(Int) ? max(1, LOG_PAGE_BYTES ÷ slot_bytes) :
                                         Base.Checked.checked_add(log_max - isodd(log_max), 2)
    Base.Checked.checked_mul(per_page, slot_bytes)
    C = typeof(_cell_pages(ranges, table.blocks, 0))
    RunLog{C,typeof(ranges)}(signals, status, ranges, labels, names, log_every,
                             log_max - isodd(log_max), per_page, slot_bytes, LogPage{C}[],
                             Dict{Int,Vector{Tuple{Vector{DiagValue},KindCounts}}}(),
                             log_every, 0, 0, 0)
end

"""The bytes of the pages the log has mapped, under a finite bound all it will map."""
_reservation_bytes(run_log::RunLog) = length(run_log.pages) * run_log.per_page * run_log.slot_bytes

# Design: §9.8, §11.2, D-137.
# A finite bound is one page of every slot it can hold.
"""
Map a page of the log, or throw the `SystemError` or `OutOfMemoryError` of a
mapping the system refuses.
"""
function _add_page!(run_log::RunLog{C}, table::SignalTable) where {C}
    slots = run_log.per_page
    status_slots, n_writers = run_log.status ? (slots, length(run_log.names)) : (0, 0)
    page = LogPage{C}(_reserved(Vector{LogStamp}, (slots,)),
                      _cell_pages(run_log.ranges, table.blocks, run_log.signals ? slots : 0),
                      _reserved(Vector{PacerStatus}, (status_slots,)),
                      _reserved(Matrix{WriterRow}, (n_writers, status_slots)))
    push!(run_log.pages, page)
    nothing
end

@inline _page_column(run_log::RunLog, slot::Int) = divrem(slot - 1, run_log.per_page) .+ 1

# Design: §9.8, §11.2, §12.3, D-137, D-230, D-274.
# At the fill point the stride doubles at once and the candidate re-tests against
# it. Under a finite bound nothing here allocates.
"""Enter one published boundary in the log, on the loop task."""
function log!(run_log::RunLog, snapshot::Snapshot)
    run_log.signals || run_log.status || return nothing
    run_log.last == 0 && (run_log.first_boundary = snapshot.boundary)
    # counted from the first endpoint's ordinal, which a restore places past zero
    ordinal = snapshot.boundary - run_log.first_boundary
    ordinal % run_log.stride == 0 && ordinal ÷ run_log.stride > run_log.log_max &&
        (run_log.stride *= 2)
    slot = ordinal % run_log.stride == 0 ?
        mod(ordinal ÷ run_log.log_every, run_log.log_max + 1) + 2 : 1
    while slot > length(run_log.pages) * run_log.per_page    # under `Inf` alone
        _add_page!(run_log, snapshot.table)
    end
    _write_slot!(run_log, slot, snapshot)
    run_log.filled = max(run_log.filled, slot - 1)
    run_log.last = slot
    nothing
end

# Design: §11.2.
"""The retained slots, oldest first: the ring's, and the first slot where it holds the newest."""
function _retained_slots(run_log::RunLog)
    slots = collect(2:run_log.filled+1)
    run_log.last == 1 && push!(slots, 1)
    sort!(slots; by = slot -> _stamp_at(run_log, slot).boundary)
end

"""The count of the log's retained slots, read off its counters alone (see `_log_line`)."""
_retained_count(run_log::RunLog) = run_log.filled + (run_log.last == 1)

function _write_slot!(run_log::RunLog, slot::Int, snapshot::Snapshot)
    page, column = _page_column(run_log, slot)
    log_page = run_log.pages[page]
    log_page.stamps[column] = LogStamp(snapshot.t, snapshot.boundary)
    run_log.signals && _copy_ranges!(log_page.cells, run_log.ranges, snapshot.table.blocks, column)
    run_log.status && _write_status!(run_log, log_page, slot, column, snapshot.status)
    nothing
end

# Design: §9.7, §11.2.
@generated _copy_ranges!(cells::NamedTuple, ranges::NamedTuple, blocks::NamedTuple, column::Int) =
    _unrolled(i -> :(_copy_ranges!(getfield(cells, $i), getfield(ranges, $i), getfield(blocks, $i), column)),
              fieldcount(cells))

function _copy_ranges!(cells::Matrix{L}, ranges::Vector{UnitRange{Int}}, block::Vector{L},
                       column::Int) where {L}
    at = (column - 1) * size(cells, 1)
    for range in ranges
        copyto!(cells, at + 1, block, first(range), length(range))
        at += length(range)
    end
    nothing
end

# Design: §11.2, §11.8, D-369.
# A drained ring is never written again, so the heap table shares it with the
# snapshot that published it.
function _write_status!(run_log::RunLog, log_page::LogPage, slot::Int, column::Int,
                        status::FrameworkStatus)
    log_page.pacer[column] = status.pacer
    noisy = false
    for (i, record) in enumerate(status.writers)
        log_page.writers[i, column] = WriterRow(record.totals,
                                                something(record.heartbeat, NaN),
                                                _task_code(record.task_state))
        noisy |= !isempty(record.recent) || record.suppressed !== NO_COUNTS
    end
    if noisy
        run_log.noisy[slot] = [(record.recent, record.suppressed) for record in status.writers]
    else
        isempty(run_log.noisy) || delete!(run_log.noisy, slot)
    end
    nothing
end

# Design: §11.2, §11.8.
"""The `FrameworkStatus` of the boundary in `slot`, built on call."""
function _status_at(run_log::RunLog, slot::Int)
    page, column = _page_column(run_log, slot)
    log_page = run_log.pages[page]
    noisy = get(run_log.noisy, slot, nothing)
    writers = Vector{WriterStatus}(undef, length(run_log.names))
    for (i, who) in enumerate(run_log.names)
        record = log_page.writers[i, column]
        recent, suppressed = noisy === nothing ? (EMPTY_RECENT, NO_COUNTS) : noisy[i]
        writers[i] = WriterStatus(who, recent, suppressed, record.totals,
                                  isnan(record.heartbeat) ? nothing : record.heartbeat,
                                  _decoded_task_state(record.task_state))
    end
    FrameworkStatus(writers, log_page.pacer[column])
end

_stamp_at(run_log::RunLog, slot::Int) =
    (((page, column) = _page_column(run_log, slot)); run_log.pages[page].stamps[column])

# Design: §11.2, §14.4.
# The address of a read in the log's narrower table, or `nothing` where a leaf
# is not kept. The whole table's ranges make it the identity.
function _logged_addr(addr::CellAddr{P,K}, ranges::NamedTuple) where {P,K}
    offsets = Int[]
    for (k, L) in enumerate(leaf_eltypes(P))
        span = addr.offsets[k] .+ (1:count(==(L), cell_types(P)))
        before, found = 0, false
        for range in getfield(ranges, _cell_key(L))
            if first(range) ≤ first(span) && last(span) ≤ last(range)
                push!(offsets, before + first(span) - first(range))
                found = true
                break
            end
            before += length(range)
        end
        found || return nothing
    end
    CellAddr{P}(Tuple(offsets))::CellAddr{P,K}
end

# Design: §11.2.
"""The table at one slot, a column view of each eltype's cells."""
_slot_table(log_page::LogPage, column::Int) = SignalTable(map(cells -> view(cells, :, column), log_page.cells))
