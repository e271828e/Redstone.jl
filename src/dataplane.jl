# The data plane (§10.7, §11, §11.1, §11.2, §11.8, §13.2). It holds the staging
# cells and their drain, the diagnostic channel and the framework status, and
# snapshot publication with the log. The cells' owners live in roster.jl, the
# device tasks in devices.jl, the trace in trace.jl, the pacer in control.jl and
# the kinds in diagnostics.jl. `stage!`, `drain!`, `publish!` and `latest` live
# in sim.jl.

# Design: §11.1, §11.4.
# The batch rides in a `Ref`, so each handoff is one pointer-width atomic
# operation and the CAS compares identity. A failed replace means the batch was
# intercepted, so the retry re-reads and never re-stages it.
"""The staging cell, one atomic reference to a writer's pending batch."""
mutable struct StagingCell{B}
    @atomic pending::Union{Nothing,Base.RefValue{B}}
end

# --- the diagnostic channel (§11.8, §13.2, Appendix C) -------------------------

# Design: §11.8, Appendix C.
# `KindCounts` keeps a field per member in this order and `_kind` a method per
# member, both written by hand.
"""The closed set of kinds the diagnostic channel carries."""
const KINDS = (MalformedDatum, OutOfClaimEntry, ClaimedFaceEntry, EntryTypeMismatch,
               ChatteringBudget, FiringBudget, StepFloor, DebtReanchor, UnboundedRun, ThreadBudget,
               DeviceCrash, DeviceJoinTimeout, ReplayDiscardedStaging, EmptyGreedyClaim)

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
end
KindCounts() = KindCounts(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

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
# Single-writer, so it takes no lock. The heartbeat is never reset after
# `attach!`, and its initial `0.0` reads stale until the first beat.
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

# Design: §11.8, §12.2.
# Called by every handle primitive a loop pass touches (see `running`).
_beat!(cell::DiagCell) = (@atomic :release cell.heartbeat = time(); nothing)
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

# Design: §10.7, §11.2, §11.8.
# Everything it holds is immutable, a copy or a vector the account has
# released, so nothing published is written again.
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

function Writer(layout::Layout, faces::Vector{Symbol})
    addrs = Tuple(layout.addr[("", f)] for f in faces)
    types = Any[_port_type(a) for a in addrs]
    probes = Dict(f => v for (f, v) in layout.root_inputs)
    placeholders = Tuple(convert(types[i], probes[faces[i]]) for i in eachindex(faces))
    blank = Batch(convert(Tuple{types...}, placeholders), ntuple(_ -> false, length(faces)))
    Writer{typeof(blank),typeof(addrs)}(faces, types, addrs, blank,
                                        StagingCell{typeof(blank)}(nothing))
end

# Design: §11.3, D-498.
# `reclaim!` holds it to rewrite this table and the harness writer, and the
# harness `stage!` from reading the writer to merging (see `reclaim!`). Device
# staging takes it per lookup, through `face_incumbent`. The loop never does.
"""The exclusivity index from face to claiming device, beside the roster's lock."""
struct ClaimIndex
    lock::ReentrantLock
    incumbents::Dict{Symbol,String}
end
ClaimIndex() = ClaimIndex(ReentrantLock(), Dict{Symbol,String}())

"""One face's incumbent, or `nothing`."""
face_incumbent(index::ClaimIndex, face::Symbol) =
    @lock index.lock get(index.incumbents, face, nothing)

# Design: §11.3, §11.4, §11.8, §14.3, Appendix C, D-044, D-492, D-494, D-498.
# `device` is `nothing` for the harness writer, which alone reads `layout`. Its
# caller holds the roster's lock, so a root input off its surface has an
# incumbent in the index.
"""
Return `entries` as a `Batch`, or `nothing` with no entry left, throwing every
`ArgumentInvalid` together before it reports the other findings into `cell`.
"""
function _normalize(writer::Writer, entries, claimed_by::ClaimIndex,
                    cell::DiagCell; device::Union{Nothing,String} = nothing,
                    layout = nothing, site::Symbol = :staging)
    staged = Any[writer.blank.staged...]
    mask = fill(false, length(writer.faces))
    findings = Diagnostic[]
    for (key, value) in entries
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
        converted = try
            convert(declared, value)
        catch
            push!(findings, device !== nothing ? EntryTypeMismatch(face, value, declared) :
                            ArgumentInvalid(call = :stage!, reason = :unconvertible,
                                            argument = face, value = value, related = declared))
            continue
        end
        if face_position === nothing    # a root input off the surface: a rostered device claims it
            push!(findings, ClaimedFaceEntry(face, claimed_by.incumbents[face], value, site))
            continue
        end
        staged[face_position] = converted
        mask[face_position] = true
    end
    any(d -> d isa ArgumentInvalid, findings) &&
        throw(DiagnosticError(Diagnostic[d for d in findings if d isa ArgumentInvalid]))
    foreach(d -> report_cell!(cell, d), findings)
    any(mask) || return nothing
    Batch(convert(typeof(writer.blank.staged), (staged...,)), (mask...,))
end

# Design: §11.4, D-202.
# Generated, so width never degrades the unroll (code_rules.md, "Source").
@generated function _merge(held::Batch{V,M}, incoming::Batch{V,M}) where {V,M}
    value_exprs = [:(incoming.mask[$i] ? incoming.staged[$i] : held.staged[$i])
                   for i in 1:fieldcount(M)]
    mask_exprs = [:(held.mask[$i] | incoming.mask[$i]) for i in 1:fieldcount(M)]
    :(Batch{V,M}(($(value_exprs...),), ($(mask_exprs...),)))
end

# Design: §11.4.
function stage_batch!(writer::Writer{B}, batch::B) where {B}
    cell = writer.cell
    while true
        held = @atomic cell.pending
        merged = held === nothing ? batch : _merge(held[], batch)
        (; success) = @atomicreplace cell.pending held => Base.RefValue{B}(merged)
        success && return nothing
    end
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

# Design: §11.4, §11.5, D-260.
# The trace records here and nowhere earlier, since only the drained batch is
# the coalesced truth. `trc` is untyped for include order alone.
function _drain!(table, writer::Writer, trc, writer_index::Int)
    taken = @atomicswap writer.cell.pending = nothing
    taken === nothing && return false
    batch = taken[]
    _apply!(table, writer.addrs, batch)
    trc === nothing || _record!(trc, writer_index, batch)
    true          # a batch reached the table: the drain's report (§10.3, D-447)
end

# --- publication (§11.2) -------------------------------------------------------

# Design: §11.2, §11.8, §12.3, Appendix B, D-489.
# A read by hand resolves against `build`, whose activation lookup takes the
# build's lock. The nominal activation it reads never changes.
"""
    Snapshot

The immutable publication of one settled [boundary](@ref g-boundary), with its
[signal table](@ref g-signal-table), its time and its counters.

A [snapshot](@ref g-snapshot) holds the whole signal table at its boundary,
[root inputs](@ref g-root-input) included, and no state. Nothing in a published
snapshot is ever written again, so a reader on any task may hold one for as long
as it likes.

[`latest`](@ref) returns the newest snapshot, [`wait_next_snapshot`](@ref) the
newest once an unseen one is published and [`logged`](@ref) the retained ones.
Read a root input or an output off a snapshot with `signal(snapshot, path, name)`,
a method of [`signal`](@ref) addressed exactly as the live table. Evaluate a
[selector](@ref g-selector), a [read set](@ref g-read-set) or a
[tap set](@ref g-taps) on it with [`gather`](@ref).

A snapshot holds these fields, beside the table that `signal` reads.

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
struct Snapshot{S<:SignalTable}
    t::Float64
    frame::Int
    boundary::Int     # the trajectory's published-boundary ordinal (§12.3, D-230); boundary zero = 0
    table::S
    build::Build      # the build it was published from, its addressing, shared, never copied (D-489)
    status::FrameworkStatus
end

# Design: §11.2, §14.4, D-437, D-440, D-488, D-489, D-511, D-516.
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

Nothing in a published snapshot is written again, so the read is safe from any
task, a running simulation's included.

A path naming no component is refused as `PathResolution`, and any other
miss as `ReadResolution`, as on the live table.

A snapshot carries no state, only ports. For a signal's live value, see
`signal(sim, path, name)` and `signal(model, path, name)`, and for snapshots
themselves, [`latest`](@ref) and [`logged`](@ref).
"""
signal(snapshot::Snapshot, path::String, name::Union{Nothing,Symbol,AbstractString} = nothing) =
    gather_cell(snapshot.table, signal_addr(snapshot.build, activation(snapshot.build, Float64).layout, path, name))

# Design: §11.2, §14.4, §14.10, D-406, D-488, D-490.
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
from any task, a running simulation's included.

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
gather(snapshot::Snapshot, @nospecialize(read_set::Reads)) =
    gather_read_set(read_set, snapshot.build, Float64, :table, snapshot.table)
gather(::Snapshot, @nospecialize(other)) = _not_a_read_set(other)

# Design: §11.2, §14.4.
# Here rather than in readers.jl for include order alone.
"""The labeled `NamedTuple` a binding's compiled `reader` gathers from `snapshot`."""
@inline gather_reads(reader::Reader{Float64,L}, snapshot::Snapshot) where {L} =
    NamedTuple{L}(_read_entries(reader.entries, snapshot.table))

# Design: §11.2.
# Its own object, apart from the plane's non-atomic fields, so the wait-free
# exchange shares no struct with loop-owned mutable state.
"""The `@atomic latest` snapshot reference, release-stored at publication."""
mutable struct Published
    @atomic latest::Union{Nothing,Snapshot}
end

# --- the log (§11.2) -----------------------------------------------------------

# Design: §11.2, §12.4, §14.5, D-023, D-137, D-261, D-274.
# At each generation's start `snaps` holds the ordinals `stride·(1..log_max)`
# past `first`'s, index by index, so the doubled stride abandons exactly the
# odd indices, which `cursor` walks. An unbounded `log_max` is `typemax(Int)`.
"""The run's log, two endpoints beside a bounded middle that re-decimates by generation."""
mutable struct SnapshotLog
    enabled::Bool
    log_max::Int                    # what bounds `live`, never the endpoints
    stride::Int                     # the effective stride, log_every · 2^generation
    first::Union{Nothing,Snapshot}  # the run's first publication (§14.5, D-274)
    last::Union{Nothing,Snapshot}   # the terminal endpoint: the latest published boundary
    snaps::Vector{Union{Nothing,Snapshot}}   # the bounded middle; `nothing` = released
    live::Int                       # retained middles: the count `log_max` bounds
    cursor::Int                     # the thinning cursor over odd indices; 0 = inactive
end

# Design: §9.8, §11.2, D-255.
function SnapshotLog(enabled::Bool, log_every::Int, log_max::Int)
    snaps = Union{Nothing,Snapshot}[]
    enabled && log_max != typemax(Int) && sizehint!(snaps, log_max)
    SnapshotLog(enabled, log_max, log_every, nothing, nothing, snaps, 0, 0)
end

# Design: §9.8, §11.2.
# `snapshot` is taken unspecialized, so each store reuses publication's one box.
# `snapshot_type` keeps the `boundary` reads static, since a dynamic read boxes
# an `Int` past 511.
function log!(snapshot_log::SnapshotLog, @nospecialize(snapshot::Snapshot),
              snapshot_type::Type{<:Snapshot})
    snapshot_log.enabled || return nothing
    if snapshot_log.first === nothing
        snapshot_log.first = snapshot
    else
        # the trajectory's ordinal rides in the snapshot (D-230), counted here
        # from the first endpoint's, which a restore places past zero (D-274);
        # one run's snapshots share one concrete type
        ordinal = (snapshot::snapshot_type).boundary -
                  (snapshot_log.first::snapshot_type).boundary
        ordinal % snapshot_log.stride == 0 && _retain!(snapshot_log, snapshot, ordinal)
    end
    snapshot_log.last = snapshot
    nothing
end

# Design: §11.2, D-137.
# At the fill point the stride doubles at once and the candidate re-tests
# against it. Each append while thinning releases one predecessor, so the bound
# holds continuously, and compaction restores the invariant (see `SnapshotLog`).
function _retain!(snapshot_log::SnapshotLog, @nospecialize(snapshot::Snapshot), ordinal::Int)
    if snapshot_log.cursor == 0 && snapshot_log.live == snapshot_log.log_max
        snapshot_log.stride *= 2
        snapshot_log.cursor = 1
        ordinal % snapshot_log.stride == 0 || return nothing
    end
    if snapshot_log.cursor > 0
        snapshot_log.snaps[snapshot_log.cursor] = nothing
        snapshot_log.live -= 1
        snapshot_log.cursor += 2
        snapshot_log.cursor > snapshot_log.log_max &&
            (filter!(!isnothing, snapshot_log.snaps); snapshot_log.cursor = 0)
    end
    push!(snapshot_log.snaps, snapshot)
    snapshot_log.live += 1
    nothing
end
