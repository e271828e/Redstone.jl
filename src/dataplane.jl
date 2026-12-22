# The data plane (§10.7, §11, §11.1, §11.2, §11.8, §13.2). It holds the staging
# cells and their drain, the diagnostic channel and the framework status, and
# snapshot publication with the log. The cells' owners live in roster.jl, the
# device tasks in devices.jl, the trace in trace.jl, the pacer in control.jl and
# the kinds in diagnostics.jl. `stage!`, `drain!`, `publish!` and `latest` live
# in sim.jl.

# Design: §11.1, §11.4.
# Every taker reaches the word and the batch through the cell's address
# (`_cell_address`), since `stage!`'s shim holds the cell untyped and a field
# atomic on an untyped object boxes its result. The word is the first field.
"""The staging cell, a writer's batch held in place under a word of three states."""
mutable struct StagingCell{B}
    @atomic state::UInt8      # CELL_EMPTY, CELL_PENDING or CELL_BUSY
    batch::B                  # read and written only by the taker that left the word busy
end

const CELL_EMPTY = 0x00
const CELL_PENDING = 0x01
const CELL_BUSY = 0x02

_cell_address(@nospecialize(cell::StagingCell)) = Ptr{UInt8}(pointer_from_objref(cell))

# Design: §11.4.
# Only the loop inside a frame tries; every other taker waits, yielding as it spins.
# A busy span holds no call into Julia code, no allocation, yield or safepoint, so an
# ordinary interrupt cannot land in it. A forced one can, and leaves the word busy for good.
"""Take a pending batch, leaving the word busy, or return `false` and take nothing."""
_try_pending!(@nospecialize(cell::StagingCell)) =
    GC.@preserve cell unsafe_replace!(_cell_address(cell), CELL_PENDING, CELL_BUSY,
                                      :acquire, :monotonic).success

"""Wait out busy, then take a pending batch as `_try_pending!` does, or return `false` on an empty cell."""
function _wait_pending!(@nospecialize(cell::StagingCell))
    GC.@preserve cell begin
        word = _cell_address(cell)
        while true
            state = unsafe_load(word, :monotonic)
            state == CELL_EMPTY && return false
            state == CELL_PENDING &&
                unsafe_replace!(word, CELL_PENDING, CELL_BUSY, :acquire, :monotonic).success &&
                return true
            yield()
        end
    end
end

"""Wait out busy and leave the word busy, returning the state it held."""
function _wait_busy!(@nospecialize(cell::StagingCell))
    GC.@preserve cell begin
        word = _cell_address(cell)
        while true
            state = unsafe_load(word, :monotonic)
            state != CELL_BUSY &&
                unsafe_replace!(word, state, CELL_BUSY, :acquire, :monotonic).success &&
                return state
            yield()
        end
    end
end

"""Leave the word at `state`, publishing what the holder wrote."""
_leave!(@nospecialize(cell::StagingCell), state::UInt8) =
    (GC.@preserve cell unsafe_store!(_cell_address(cell), state, :release); nothing)

# Copied by a load ahead of the leave, so the copy never reads a later stage.
"""The batch of `cell`, which the caller holds busy."""
_held_batch(cell::StagingCell{B}) where {B} =
    GC.@preserve cell unsafe_load(Ptr{B}(_cell_address(cell) + fieldoffset(StagingCell{B}, 2)))

# --- the diagnostic channel (§11.8, §13.2, Appendix C) -------------------------

# Design: §11.8, Appendix C.
# `KindCounts` keeps a field per member in this order and `_kind` a method per
# member, both written by hand.
"""The closed set of kinds the diagnostic channel carries."""
const KINDS = (MalformedDatum, OutOfClaimEntry, ClaimedFaceEntry, EntryTypeMismatch,
               ChatteringBudget, FiringBudget, StepFloor, DebtReanchor, UnboundedRun, ThreadBudget,
               DeviceCrash, DeviceJoinTimeout, ReplayDiscardedStaging, EmptyGreedyClaim, LogMemory)

"""The closed set as a union, what a ring holds and `report_cell!` admits."""
const DiagValue = Union{KINDS...}

# Design: §11.8.
# A fixed-shape isbits record, never a `Dict`, with a field per kind in
# `KINDS`'s order.
"""The per-kind counts, of a batch's suppressed diagnostics or of a loop's totals."""
struct KindCounts
    malformed::Int
    out_of_claim::Int
    claimed_face::Int
    type_mismatch::Int
    chattering::Int
    firing::Int
    step_floor::Int
    reanchor::Int
    unbounded::Int
    thread_budget::Int
    crash::Int
    join_timeout::Int
    replay_discarded::Int
    empty_greedy::Int
    log_memory::Int
end
KindCounts() = KindCounts(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

# Defined on the type, so a renderer names a kind no retained value carries.
_kind(::Type{MalformedDatum})   = :malformed  # COV_EXCL_LINE
_kind(::Type{OutOfClaimEntry})  = :out_of_claim  # COV_EXCL_LINE
_kind(::Type{ClaimedFaceEntry}) = :claimed_face  # COV_EXCL_LINE
_kind(::Type{EntryTypeMismatch}) = :type_mismatch  # COV_EXCL_LINE
_kind(::Type{ChatteringBudget}) = :chattering  # COV_EXCL_LINE
_kind(::Type{FiringBudget})     = :firing  # COV_EXCL_LINE
_kind(::Type{StepFloor})        = :step_floor  # COV_EXCL_LINE
_kind(::Type{DebtReanchor})     = :reanchor  # COV_EXCL_LINE
_kind(::Type{UnboundedRun})     = :unbounded  # COV_EXCL_LINE
_kind(::Type{ThreadBudget})     = :thread_budget  # COV_EXCL_LINE
_kind(::Type{DeviceCrash})      = :crash  # COV_EXCL_LINE
_kind(::Type{DeviceJoinTimeout}) = :join_timeout  # COV_EXCL_LINE
_kind(::Type{ReplayDiscardedStaging}) = :replay_discarded  # COV_EXCL_LINE
_kind(::Type{EmptyGreedyClaim}) = :empty_greedy  # COV_EXCL_LINE
_kind(::Type{LogMemory})        = :log_memory  # COV_EXCL_LINE
_kind(d::DiagValue) = _kind(typeof(d))

_bump(counts::KindCounts, kind::Symbol) =
    KindCounts((getfield(counts, f) + (f === kind) for f in fieldnames(KindCounts))...)
Base.:+(a::KindCounts, b::KindCounts) =
    KindCounts((getfield(a, f) + getfield(b, f) for f in fieldnames(KindCounts))...)
_total(counts::KindCounts) = sum(f -> getfield(counts, f), fieldnames(KindCounts))

# Design: §11.8.
"""The ring's capacity, which is the channel's rate limit."""
const DIAG_RING = 16

# Design: §11.8.
# Immutable, since the CAS handoff needs value semantics. An append builds a new
# batch, and a drained batch is never written again.
"""
One frame's ring of diagnostics, at most `DIAG_RING`, and the per-kind counts
of what the ring could not hold.
"""
struct DiagBatch
    ring::Vector{DiagValue}
    suppressed::KindCounts
end

# Design: §11.8.
"""The shared empty batch the drain swaps in, and a quiet frame gets back."""
const EMPTY_DIAG = DiagBatch(DiagValue[], KindCounts())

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

# Design: §11.8.
# A CAS, since the drain swaps the batch out from another task. A failed
# replace means the batch was taken, so the retry appends to the fresh one.
function report_cell!(cell::DiagCell, occurrence::DiagValue)
    while true
        current = @atomic cell.batch
        next = length(current.ring) < DIAG_RING ?
            DiagBatch(push!(copy(current.ring), occurrence), current.suppressed) :
            DiagBatch(current.ring, _bump(current.suppressed, _kind(occurrence)))
        (; success) = @atomicreplace cell.batch current => next
        success && return nothing
    end
end

# Design: §11.8.
# Always a swap, never a load first, so no load-only path goes untested on
# healthy runs. A quiet frame allocates nothing.
_take!(cell::DiagCell) = @atomicswap cell.batch = EMPTY_DIAG

# Design: §11.6, §11.8, §12.2, D-539.
# Called by every handle primitive a loop pass touches (see `running`). The
# safepoint lets a collection past a loop that polls without allocating.
_beat!(cell::DiagCell) = (GC.safepoint(); @atomic :release cell.heartbeat = time(); nothing)
_heartbeat(cell::DiagCell) = @atomic :acquire cell.heartbeat

# Design: §11.8.
"""The shared empty delta, one object for every quiet writer's `recent`."""
const EMPTY_RECENT = DiagValue[]

# Design: §11.8.
# The first publication after a drain takes `recent` and `suppressed`, so a
# reader at any cadence sees each occurrence once.
"""The loop's private account of one writer, its pending delta and its totals."""
mutable struct WriterAccount
    recent::Vector{DiagValue}
    suppressed::KindCounts
    totals::KindCounts
end
WriterAccount() = WriterAccount(EMPTY_RECENT, KindCounts(), KindCounts())

function _reset!(account::WriterAccount)
    account.recent = EMPTY_RECENT
    account.suppressed = KindCounts()
    account.totals = KindCounts()
    nothing
end

# Design: §11.8.
function _fold!(account::WriterAccount, cell::DiagCell)
    batch = _take!(cell)
    batch === EMPTY_DIAG && return nothing
    counts = batch.suppressed
    for occurrence in batch.ring
        counts = _bump(counts, _kind(occurrence))
    end
    account.recent = account.recent === EMPTY_RECENT ? copy(batch.ring) :
                                                       append!(account.recent, batch.ring)
    account.suppressed = account.suppressed + batch.suppressed
    account.totals = account.totals + counts
    nothing
end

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
- `recent`: the diagnostics the writer reported since the previous
  [frame top](@ref g-frame), at most 16 per
  [diagnostic cell](@ref g-diagnostic-cell), of which the loop's record folds
  two, carried by this snapshot alone.
- `suppressed`: the counts by [kind](@ref g-kind) of the diagnostics dropped
  past those 16.
- `totals`: the counts by kind since the account was last reset, by a call that
  opens a run or by `run!` or `replay!` starting, and which never decrease
  between those.
- `heartbeat`: a rostered device's [heartbeat](@ref g-heartbeat), in seconds as
  `time()` gives them.
- `task_state`: the state of a rostered device's task, `:none`, `:running` or
  `:done`.

A rostered device's `who` is its roster label, such as `"device 1 (Pad)"`. The
harness writer's is `"harness"`, and the loop's is `"loop"`.

`task_state` is `:none` outside `run!` and `replay!`. Inside them it is
`:running` while the task lives, and `:done` once it has ended or when the
device has no live task of its own. The harness writer and the loop have no task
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

# Design: §11.8, D-203, D-317.
"""One writer's share of the tail residue, its final ring and the counts it refused."""
struct ResidueRecord
    writer::String
    recent::Vector{DiagValue}
    suppressed::KindCounts
end

# Design: §10.7, D-269.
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
end
PacerStatus(::Nothing) = PacerStatus(Inf, 0.0, 0.0, 0, 0, 0.0, 0, 0.0)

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

# Design: §11.4, D-202.
# Never a tuple of `Union{Nothing,Tᵢ}`, whose touched-face patterns would each
# be a concrete type and make the drain's scatter specialize per pattern.
"""One writer's staged values and their touched mask, as two positional tuples."""
struct Batch{V<:Tuple,M<:Tuple}
    staged::V                  # position → the staged (or placeholder) value
    mask::M                  # position → touched this time (NTuple{n,Bool})
end

# Design: §11.3, §11.4, D-202.
"""
One write surface compiled at a stopped-sim point, its schema, types, addresses
and blank batch beside its staging cell.
"""
struct Writer{B<:Batch,A<:Tuple}
    faces::Vector{Symbol}    # position → face name: the schema
    types::Vector{Any}       # position → the root input's declared type Tᵢ
    addrs::A                 # position → the root input's cell address
    blank::B                 # placeholders under an all-clear mask
    cell::StagingCell{B}
end

_port_type(::CellAddr{P,K}) where {P,K} = P

# Design: §11.5, D-543.
# The trace's decode reads its values' types here too, so a writer and the
# bytes it recorded cannot disagree.
"""Each face's declared root-input type, by position."""
_face_types(layout::Layout, faces::Vector{Symbol}) =
    Any[_port_type(layout.addr[("", f)]) for f in faces]

function Writer(layout::Layout, faces::Vector{Symbol})
    addrs = Tuple(layout.addr[("", f)] for f in faces)
    types = _face_types(layout, faces)
    probes = Dict(f => v for (f, v) in layout.root_inputs)
    placeholders = Tuple(convert(types[i], probes[faces[i]]) for i in eachindex(faces))
    blank = Batch(convert(Tuple{types...}, placeholders), ntuple(_ -> false, length(faces)))
    Writer{typeof(blank),typeof(addrs)}(faces, types, addrs, blank,
                                        StagingCell{typeof(blank)}(CELL_EMPTY, blank))
end

# Design: §11.3, D-498, D-536.
# `reclaim!` holds it to install this table and the harness writer, and the
# harness `stage!` from reading the writer to merging (see `reclaim!`). Device
# staging takes it per lookup, through `face_incumbent`. The loop never does.
"""The exclusivity index from face to claiming device, beside the roster's lock."""
mutable struct ClaimIndex
    const lock::ReentrantLock
    incumbents::Dict{Symbol,String}
end
ClaimIndex() = ClaimIndex(ReentrantLock(), Dict{Symbol,String}())

"""One face's incumbent, or `nothing`."""
face_incumbent(index::ClaimIndex, face::Symbol) =
    @lock index.lock get(index.incumbents, face, nothing)

# Design: §11.4, §11.6, §12.7, D-104, D-202, D-546.
# Takes the writer untyped, so the call into it is static whatever the writer's
# type and specializes on the pairs' types alone.
"""Stage `writes` into `writer`'s cell, or record or throw what a finding requires."""
function stage_writes!(@nospecialize(writer::Writer), writes::Tuple{Vararg{Pair}},
                       claimed_by::ClaimIndex, diag_cell::DiagCell,
                       device::Union{Nothing,String}, layout)
    isempty(writes) && return nothing
    positions = _typed_positions(writer.faces, writer.types, writes)
    all(>(0), positions) ? _merge_cell!(writer.cell, positions, writes) :
                           _stage_findings!(writer, writes, claimed_by, diag_cell, device, layout)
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

# This test and the one in `_stage_findings!` are all that keep a value of
# another type out of the raw store in `_store_values!`.
"""The position of `key`'s face, or 0 off the surface or for a `value_type` not its face's."""
function _typed_position(faces::Vector{Symbol}, types::Vector{Any}, key, value_type::Type)
    position = something(findfirst(==(Symbol(key)), faces), 0)
    position > 0 && types[position] === value_type ? position : 0
end

# Design: §11.3, §11.4, §11.8, Appendix C, D-044, D-492, D-494, D-498, D-546.
# `device` is `nothing` for the harness writer, which alone reads `layout`. Its
# caller holds the roster's lock, so a root input off its surface has an
# incumbent in the index.
"""
Stage each standing entry of `writes`, throwing every `ArgumentInvalid` together
before it reports the other findings into `diag_cell`.
"""
@noinline function _stage_findings!(@nospecialize(writer::Writer), @nospecialize(writes::Tuple),
                                    claimed_by::ClaimIndex, diag_cell::DiagCell,
                                    device::Union{Nothing,String}, layout)
    positions, standing = Int[], Pair[]
    findings = Diagnostic[]
    for write in writes
        (key, value) = write
        face = Symbol(key)
        face_position = findfirst(==(face), writer.faces)
        if face_position === nothing && device !== nothing
            push!(findings, OutOfClaimEntry(face, value, writer.faces,
                                            face_incumbent(claimed_by, face)))
            continue
        elseif face_position === nothing && !any(r -> first(r) === face, layout.root_inputs)
            root_faces = Symbol[f for (f, _) in layout.root_inputs]
            push!(findings, ArgumentInvalid(call = :stage!, reason = :unknown_root_input,
                                            argument = face, value = value,
                                            vocabulary = root_faces))
            continue
        end
        # A harness face off the surface is a root input still, and its value is
        # checked against the declared type before the roster is read (D-494).
        declared = face_position === nothing ? _port_type(layout.addr[("", face)]) :
                                               writer.types[face_position]
        if fieldtype(typeof(write), 2) !== declared    # `_typed_position`'s comparison
            push!(findings, device !== nothing ? EntryTypeMismatch(face, value, declared) :
                            ArgumentInvalid(call = :stage!, reason = :type_mismatch,
                                            argument = face, value = value, related = declared))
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
        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))
    foreach(d -> report_cell!(diag_cell, d), findings)
    isempty(standing) || _merge_cell!(writer.cell, Tuple(positions), Tuple(standing))
    nothing
end

# Design: §11.4, D-202.
# Read off the cell's type, so the shim needs no parameter of the writer's.
"""
The batch's values tuple type, the byte offsets from the cell's address of that
tuple and of the mask, and the mask's size in bytes.
"""
function _batch_layout(@nospecialize(cell::StagingCell))
    cell_type = typeof(cell)::DataType
    batch_type = fieldtype(cell_type, 2)::DataType
    at = Int(fieldoffset(cell_type, 2))
    (fieldtype(batch_type, 1)::DataType, at + Int(fieldoffset(batch_type, 1)),
     at + Int(fieldoffset(batch_type, 2)), UInt(sizeof(fieldtype(batch_type, 2)::DataType)::Int))
end

# A closure capturing the values type would be a type per batch, built at the call.
@generated _value_offsets(values_type::DataType, values_at::Int, positions::NTuple{N,Int}) where {N} =
    _unrolled_tuple(i -> :(values_at + Int(fieldoffset(values_type, positions[$i]))), N)

# Design: §11.1, §11.4, D-104, D-202.
# Every offset is read before the take, and an empty cell's stale mask of bytes
# is cleared first.
"""Write each value of `writes` at its position into `cell`'s batch, the newest winning, and leave it pending."""
function _merge_cell!(@nospecialize(cell::StagingCell), positions::Tuple{Vararg{Int}},
                      writes::Tuple)
    values_type, values_at, mask_at, mask_size = _batch_layout(cell)
    value_ats = _value_offsets(values_type, values_at, positions)
    GC.@preserve cell begin
        address = _cell_address(cell)
        _wait_busy!(cell) == CELL_EMPTY && Libc.memset(address + mask_at, 0, mask_size)
        _store_values!(address, value_ats, writes)
        for position in positions
            unsafe_store!(address + mask_at + position - 1, 0x01)
        end
        _leave!(cell, CELL_PENDING)
    end
    nothing
end

@generated function _store_values!(address::Ptr{UInt8}, value_ats::Tuple, writes::Tuple)
    statements = Expr(:block, Expr(:meta, :inline))
    for i in 1:fieldcount(writes)
        push!(statements.args, :(unsafe_store!(Ptr{$(fieldtype(fieldtype(writes, i), 2))}(address + value_ats[$i]),
                                               writes[$i].second)))
    end
    push!(statements.args, :nothing)
    statements
end

# Design: §11.4, D-202.
@generated function _apply!(table, addrs::Tuple, batch::Batch)
    statements = [:(batch.mask[$i] && scatter_cell!(table, addrs[$i], batch.staged[$i]))
                  for i in 1:fieldcount(fieldtype(batch, :mask))]
    quote
        $(statements...)
        nothing
    end
end

# Design: §11.4, §11.5, §12.7, D-543.
# The record precedes the scatter, so a page refused inside `_record!` throws
# before the table is touched. A replay thunk calls it too. `trc` is untyped
# for include order alone.
"""Record `batch` into the run's trace under `writer_index`, then apply it to `table`."""
function _record_and_apply!(table, addrs::Tuple, batch::Batch, trc, writer_index::Int)
    trc === nothing || _record!(trc, writer_index, batch)
    _apply!(table, addrs, batch)
    nothing
end

# Design: §11.4, §11.5, D-260.
# The trace records here and nowhere earlier, since only the drained batch is
# the coalesced truth.
function _drain!(table, writer::Writer, trc, writer_index::Int)
    cell = writer.cell
    _try_pending!(cell) || return false   # a stage in flight leaves its batch to the next frame top
    batch = _held_batch(cell)
    _leave!(cell, CELL_EMPTY)
    _record_and_apply!(table, writer.addrs, batch, trc, writer_index)
    true          # a batch reached the table: the drain's report (§10.3, D-447)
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

Read a root input or an output off a snapshot with `signal(snapshot, path, name)`,
a method of [`signal`](@ref) addressed exactly as the live table. Evaluate a
[selector](@ref g-selector), a [read set](@ref g-read-set) or a
[tap set](@ref g-taps) on it with [`gather`](@ref).

A snapshot holds these fields, beside the table that `signal` reads. User code
reads them and never assigns them.

- `t`: the boundary time.
- `frame`: the [frame](@ref g-frame) index, the frames completed since the
  trajectory's origin at a frame top and the frame in progress at an event
  boundary inside one.
- `boundary`: the boundary ordinal, counting the trajectory's published
  boundaries from `0` at [boundary zero](@ref g-boundary-zero).
- `status`: the [framework status](@ref g-framework-status), with one
  [`WriterStatus`](@ref) per writer in `status.writers` and the pacer's record
  in `status.pacer`.
"""
mutable struct Snapshot{ST<:SignalTable}
    t::Float64
    frame::Int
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
    Snapshot(snapshot.t, snapshot.frame, snapshot.boundary, snapshot.counter,
             capture_table(snapshot.table), snapshot.build,
             FrameworkStatus(copy(snapshot.status.writers), snapshot.status.pacer))

# Design: §11.2, §11.8, §12.3, D-540.
# A take copies through it. The writers vector grows only where the roster did.
"""Copy `source`'s publication into `snapshot`'s own table and status, and return `snapshot`."""
function capture_snapshot!(snapshot::Snapshot{ST}, source::Snapshot{ST}) where {ST}
    snapshot.t, snapshot.frame = source.t, source.frame
    snapshot.boundary = source.boundary
    capture_table!(snapshot.table, source.table)
    writers = snapshot.status.writers
    copyto!(resize!(writers, length(source.status.writers)), source.status.writers)
    snapshot.status = FrameworkStatus(writers, source.status.pacer)
    snapshot.counter = source.counter   # last, so a throw above never makes a later take skip its copy
    snapshot
end

# Design: §11.2, §14.4, D-437, D-440, D-488, D-489, D-511, D-516, D-540.
"""
    signal(snapshot::Snapshot, path::String, name::Union{Nothing,Symbol,AbstractString} = nothing) -> Any

Return a [signal](@ref g-signal)'s value in the [snapshot](@ref g-snapshot)'s
[signal table](@ref g-signal-table), as published at its
[boundary](@ref g-boundary).

A snapshot carries the whole signal table, [root inputs](@ref g-root-input)
included. Address a signal exactly as in the live table, by its
[component](@ref g-component)'s path and a name the table holds there, a
`Symbol` or a string, matched whole. Below the root, the name of an input
[face](@ref g-face) reads the cell that feeds it, a root input or the feeding
component's port. Leave the name out to read a [bare](@ref g-bare-contract) port,
the port `y`. An [assembly](@ref g-assembly)'s own path addresses its output
faces. The empty path addresses the root inputs and the outputs the root
exports, or a [primitive](@ref g-primitive) root's own ports.

`signal` is a [value read](@ref g-value-read). It returns what one cell holds,
and Julia's own access walks the value, as in
`signal(snapshot, "plant", :pose).q[2]`. A [selector](@ref g-selector)
takes a [leaf address](@ref g-leaf-address) instead, and [`gather`](@ref)
evaluates one on the snapshot.

The read is safe from any task, a running simulation's included, on a snapshot
from [`latest`](@ref) on the simulation or from `copy`. A device's own snapshot
is read on the task that takes it, since the handle's next take rewrites it.

A path naming no component is refused as `PathResolution`, and any other
miss as `ReadResolution`, as on the live table.

A snapshot carries no state, only ports. For a signal's live value, see
`signal(sim, path, name)` and `signal(model, path, name)`, and for snapshots
themselves, [`latest`](@ref).
"""
signal(snapshot::Snapshot, path::String, name::Union{Nothing,Symbol,AbstractString} = nothing) =
    gather_cell(snapshot.table, signal_addr(snapshot.build, activation(snapshot.build, Float64).layout, path, name))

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
"""One retained boundary's stamps: its time, its frame index and its ordinal."""
struct LogStamp
    t::Float64
    frame::Int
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
function _reserved(::Type{A}, dims::Tuple) where {A<:Array}
    prod(dims) == 0 && return A(undef, dims)
    _mapped(A, dims, prod(dims) * sizeof(eltype(A)))   # a log's size bounded by `RunLog`'s checks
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
        array = Mmap.mmap(A, dims; shared = false)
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
# The thinning moves slot numbers, never rows. The `k`-th retained append of a
# generation releases `order[2k - 1]`, moves `order[2k]` to `next[k]` and takes
# `next[log_max ÷ 2 + k]`, and the generation's last swaps the two lists.
"""
The run's log in storage it owns: a slot per retained boundary, the newest
boundary in a slot of its own while no retention holds it.
"""
mutable struct RunLog{C<:NamedTuple,R<:NamedTuple}
    const signals::Bool
    const status::Bool
    const ranges::R                     # per leaf eltype, the sorted ranges of the live block it keeps
    const labels::Vector{Symbol}        # a selection's labels, a refusal's candidates
    const names::Vector{String}         # the writers, in drain order, fixed at the door
    const log_max::Int                  # what bounds `live`, never the endpoints; `typemax(Int)` for `Inf`
    const per_page::Int
    const slot_bytes::Int
    const pages::Vector{LogPage{C}}
    const noisy::Dict{Int,Vector{Tuple{Vector{DiagValue},KindCounts}}}   # by slot
    stride::Int                         # log_every · 2^generation
    n_slots::Int                        # the slots ever claimed
    const free::Vector{Int}
    first::Int                          # the first endpoint's slot; 0 before any publication
    first_boundary::Int
    last::Int
    last_alone::Bool                    # `last` is held by no retention
    order::Vector{Int}                  # mapped, `log_max` long; empty under `Inf` (see `_place!`)
    n_order::Int                        # the entries of `order` in use
    next::Vector{Int}
    live::Int                           # retained middles, the count `log_max` bounds
    cursor::Int                         # the next odd index to release; 0 when not thinning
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
            bytes += sizeof(eltype(block)) * sum(length, kept; init = 0)
        end
    end
    status ? bytes + sizeof(PacerStatus) + n_writers * sizeof(WriterRow) : bytes
end

# Design: §9.8, §11.2, D-137.
"""
A run's log over `table`, `ranges` the cells it keeps, with no storage yet, or
throw the `OverflowError` of a reservation whose size no `Int` holds.
"""
function RunLog(signals::Bool, status::Bool, ranges::NamedTuple, labels::Vector{Symbol},
                names::Vector{String}, log_every::Int, log_max::Int, table::SignalTable)
    slot_bytes = _slot_bytes(signals, status, ranges, table.blocks, length(names))
    bounded = log_max != typemax(Int)
    per_page = bounded ? Base.Checked.checked_add(log_max, 2) : max(1, LOG_PAGE_BYTES ÷ slot_bytes)
    bounded && Base.Checked.checked_add(Base.Checked.checked_mul(per_page, slot_bytes),
                                        Base.Checked.checked_mul(2 * sizeof(Int), log_max))
    C = typeof(_cell_pages(ranges, table.blocks, 0))
    RunLog{C,typeof(ranges)}(signals, status, ranges, labels, names, log_max, per_page,
                             slot_bytes, LogPage{C}[],
                             Dict{Int,Vector{Tuple{Vector{DiagValue},KindCounts}}}(),
                             log_every, 0, sizehint!(Int[], 4), 0, 0, 0, false,
                             Int[], 0, Int[], 0, 0)
end

# Design: §9.8, §11.2.
# The collection reads it ahead of the mapping, `show` and the advisory after.
"""
The bytes the log reserves: under a finite bound its page and index lists, from
the door on, and under `Inf` the pages mapped so far.
"""
function _reservation_bytes(run_log::RunLog)
    run_log.signals || run_log.status || return 0
    page_bytes = run_log.per_page * run_log.slot_bytes
    run_log.log_max == typemax(Int) ? length(run_log.pages) * page_bytes :
                                      page_bytes + 2 * sizeof(Int) * run_log.log_max
end

# Design: §9.8, §11.2, D-137.
# A finite bound is one page of every slot it can hold, reserved here. A
# refusal leaves what it mapped to the collector.
"""
Map a finite log's index lists and its page, or throw the `SystemError` or
`OutOfMemoryError` of a reservation the system refuses.
"""
function _reserve!(run_log::RunLog, table::SignalTable)
    _reservation_bytes(run_log) == 0 && return nothing
    run_log.order = _reserved(Vector{Int}, (run_log.log_max,))
    run_log.next = _reserved(Vector{Int}, (run_log.log_max,))
    _add_page!(run_log, table)
    nothing
end

# Design: §11.2.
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

# Design: §9.8, §11.2, §12.3, D-230, D-274.
# Every boundary is written once, into `last`'s slot, which a retained boundary
# keeps. Under a finite bound nothing here allocates.
"""Enter one published boundary in the log, on the loop task."""
function log!(run_log::RunLog, snapshot::Snapshot)
    run_log.signals || run_log.status || return nothing
    if run_log.first == 0
        slot = _claim_slot!(run_log, snapshot.table)
        _write_slot!(run_log, slot, snapshot)
        run_log.first = run_log.last = slot
        run_log.first_boundary = snapshot.boundary
        run_log.last_alone = false
        return nothing
    end
    run_log.last_alone && push!(run_log.free, run_log.last)
    # counted from the first endpoint's ordinal, which a restore places past zero
    ordinal = snapshot.boundary - run_log.first_boundary
    retained = ordinal % run_log.stride == 0 && _make_room!(run_log, ordinal)
    slot = _claim_slot!(run_log, snapshot.table)
    _write_slot!(run_log, slot, snapshot)
    retained && _place!(run_log, slot)
    run_log.last = slot
    run_log.last_alone = !retained
    nothing
end

# Design: §11.2.
# An unbounded log adds a page when its slots run out. The count rises after it,
# so a refused page skips no slot (see `_place!`).
function _claim_slot!(run_log::RunLog, table::SignalTable)
    isempty(run_log.free) || return pop!(run_log.free)
    run_log.n_slots == length(run_log.pages) * run_log.per_page && _add_page!(run_log, table)
    run_log.n_slots += 1
end

# Design: §11.2, D-137.
# At the fill point the stride doubles at once and the candidate re-tests
# against it. While thinning, each retained append first releases the slot at
# the cursor, so the bound holds continuously.
function _make_room!(run_log::RunLog, ordinal::Int)
    if run_log.cursor == 0 && run_log.live == run_log.log_max
        run_log.stride *= 2
        run_log.cursor = 1
        ordinal % run_log.stride == 0 || return false
    end
    if run_log.cursor > 0
        slot = run_log.order[run_log.cursor]
        push!(run_log.free, slot)
        run_log.live -= 1
    end
    true
end

# Design: §9.8, §11.2, D-137.
# An unbounded log keeps no list. It thins nothing and frees only a lone
# `last`, whose slot the next boundary takes back, so its middle is always the
# slots `2:live+1`.
function _place!(run_log::RunLog, slot::Int)
    run_log.live += 1
    run_log.log_max == typemax(Int) && return nothing
    if run_log.cursor == 0
        run_log.n_order += 1
        run_log.order[run_log.n_order] = slot
        return nothing
    end
    k = (run_log.cursor + 1) ÷ 2
    2k ≤ run_log.log_max && (run_log.next[k] = run_log.order[2k])
    run_log.next[run_log.log_max ÷ 2 + k] = slot
    run_log.cursor += 2
    if run_log.cursor > run_log.log_max
        run_log.order, run_log.next = run_log.next, run_log.order
        run_log.cursor = 0
    end
    nothing
end

# Design: §11.2.
# While thinning, the middle is the moved survivors, the part of `order` the
# cursor has not reached, and this generation's appends.
"""The retained slots, oldest first: the first endpoint, the middle, and `last` where it is alone."""
function _retained_slots(run_log::RunLog)
    slots = Int[]
    run_log.first == 0 && return slots
    push!(slots, run_log.first)
    if run_log.log_max == typemax(Int)
        append!(slots, 2:run_log.live+1)         # see `_place!`
    elseif run_log.cursor == 0
        append!(slots, view(run_log.order, 1:run_log.n_order))
    else
        k = (run_log.cursor - 1) ÷ 2
        half = run_log.log_max ÷ 2
        append!(slots, view(run_log.next, 1:k))
        append!(slots, view(run_log.order, 2k+1:run_log.log_max))
        append!(slots, view(run_log.next, half+1:half+k))
    end
    run_log.last_alone && push!(slots, run_log.last)
    slots
end

"""The count of the log's retained slots, read off its counters alone (see `_log_line`)."""
_retained_count(run_log::RunLog) =
    run_log.first == 0 ? 0 : 1 + run_log.live + run_log.last_alone

function _write_slot!(run_log::RunLog, slot::Int, snapshot::Snapshot)
    page, column = _page_column(run_log, slot)
    log_page = run_log.pages[page]
    log_page.stamps[column] = LogStamp(snapshot.t, snapshot.frame, snapshot.boundary)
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
        noisy |= !isempty(record.recent) || record.suppressed !== KindCounts()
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
        recent, suppressed = noisy === nothing ? (EMPTY_RECENT, KindCounts()) : noisy[i]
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
        span = addr.offsets[k] .+ (1:count(==(L), leaf_types(P)))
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
    CellAddr{P,K}(Tuple(offsets))
end

# Design: §11.2.
"""The table at one slot, a column view of each eltype's cells."""
_slot_table(log_page::LogPage, column::Int) = SignalTable(map(cells -> view(cells, :, column), log_page.cells))
