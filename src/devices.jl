# The device contract (§11.1, §11.6). The file holds the handle, the four
# authoring functions, the handle primitives, the panel kit (§11.7, D-270), and
# the wrapper and spawn of the device tasks. The control plane the handle reads
# is control.jl's (§12.3), and the run bracket around the spawn is sim.jl's
# (§12.4). Nothing here names a `Simulation`, so the file precedes sim.jl.

# Design: §11.2, §11.6, §11.7, §12.3, §12.4, D-244, D-261, D-270, D-537, D-540.
# `B` makes `binding(handle)` type-stable, `G` the gather, and `ST` the
# snapshot `latest` and `wait_next_snapshot` fill. One task at a time takes on a
# handle, since a take rewrites `snapshot`.
"""
    DeviceHandle

The one object every attached [device](@ref g-device) receives, carrying what
the device may read, stage and control.

[`attach!`](@ref) returns the handle, and the framework passes the same handle
to the device's [`loop`](@ref) on the device's own task. It carries
capabilities, not the simulation.

- Read: [`latest`](@ref) and [`wait_next_snapshot`](@ref) return the handle's
  own [snapshot](@ref g-snapshot), filled with the newest publication, and
  [`gather`](@ref) runs the [binding](@ref g-binding)'s reads over one.
- Stage: [`stage!`](@ref) writes [root inputs](@ref g-root-input) inside the
  device's [claim](@ref g-claim). [`report!`](@ref) reports a
  [malformed datum](@ref g-bad-datum).
- Control: [`running`](@ref) says whether `run!` or `replay!` goes on, and
  [`stop!`](@ref) requests a stop.

The handle also carries the attachment's binding, read back with
[`binding`](@ref). The loop's [`map_input`](@ref) and [`map_output`](@ref) calls
take it from the handle, so the device need not carry its configuration. The
reads a GUI device uses to show its widgets, [`port_views`](@ref),
[`pending`](@ref) and [`peek`](@ref), take the handle too.

The handle's reads rewrite its one snapshot, so they are called from one task
at a time. A device that reads on a second task hands it `copy(snapshot)`.

After [`detach!`](@ref) ends the [roster](@ref g-roster) entry, the handle still
exists and its reads stay legal. Its two write calls, `stage!` and `report!`,
are refused as `DeviceContractMismatch` instead of landing where nothing reads
them.
"""
mutable struct DeviceHandle{B<:AbstractBinding,G<:Union{Nothing,Reader},ST<:SignalTable}
    const who::String
    const b::B
    const writer::Writer
    const claimedby::ClaimIndex                 # the plane's exclusivity index, by reference
    const control::Control
    const published::Published{ST}
    const hazard::HazardSlot{ST}                # names the pooled snapshot a take copies
    const snapshot::Snapshot{ST}                # the one a take fills and returns
    const diag_cell::DiagCell
    const gatherer::G                           # the compiled reads; nothing without an output side
    const structure::Structure                  # the build's rows, for the panel kit's bake (§11.7, D-270)
    const layout::Layout                        # the nominal activation's addresses, likewise
    last_seen::Int
    @atomic detached::Bool                      # set by detach! (D-244), read by the write primitives
end

# Design: D-244.
_assert_attached(handle::DeviceHandle) =
    (@atomic :acquire handle.detached) && throw(DiagnosticError(
        DeviceContractMismatch(device = handle.who, reason = :detached)))

# --- the authoring contract (§11.6) --------------------------------------------

# Design: §11.6, §12.4, §12.4(3), Appendix C, D-366.
"""
    init!(dev::AbstractDevice) -> Nothing

Initialize the [device](@ref g-device)'s resources at the start of each run,
before the device's task starts.

`init!` is one of a device's three optional hooks, beside [`shutdown!`](@ref)
and [`unblock!`](@ref). The default does nothing, so a device that holds no
resources defines no method.

[`run!`](@ref) and [`replay!`](@ref) call it once per attached device, in
attachment order, before any device's [`loop`](@ref) starts. It acquires what
the run needs, such as a socket or a file. It need not clean up after a throw,
since `shutdown!` does that.

A throw inside `init!` is reported as `DeviceCrash` into the device's
[diagnostic cell](@ref g-diagnostic-cell). `shutdown!` runs on the partially
initialized device. The run goes on without the device. If its attachment set
[`should_abort`](@ref g-should_abort), the failure also requests a stop.
"""
init!(::AbstractDevice) = nothing

# Design: §11.6, §12.4, D-138, D-268, D-372.
"""
    shutdown!(dev::AbstractDevice) -> Nothing

Release the [device](@ref g-device)'s resources once its loop has returned or
thrown, or once its `init!` has thrown.

`shutdown!` is one of a device's three optional hooks, beside [`init!`](@ref)
and [`unblock!`](@ref). The default does nothing. The framework calls it
after the device's [`loop`](@ref) returns or throws, and after an `init!` that
threw. It must therefore tolerate a partially initialized device, closing only
what is open. A `shutdown!` written that way is also safe when an
[interrupt](@ref g-operator-interrupt) at the wrong moment calls it twice, or
with no `init!` before it.

A throw inside `shutdown!` is logged as a warning that the device's resources
may leak, and the run's shutdown goes on.
"""
shutdown!(::AbstractDevice) = nothing

# Design: §11.6, §12.4, §12.4(3), D-402.
# `_unblocks` compares with this default through `which` to find an override.
"""
    unblock!(dev::AbstractDevice) -> Nothing

Make the [device](@ref g-device)'s loop return from its own blocking call once
[`running`](@ref) reads `false`.

`unblock!` is one of a device's three optional hooks, beside [`init!`](@ref) and
[`shutdown!`](@ref). The default does nothing. The framework calls it as the
run shuts down, after the final [snapshot](@ref g-snapshot) is published and
every [`wait_next_snapshot`](@ref) has been woken. A device whose [`loop`](@ref)
blocks in a call of its own, such as a socket read, overrides it to make that
call return, for example by closing the socket.

The call runs on the task that advances the simulation, not on the device's.
The `join_timeout` does not bound it, so the override must return promptly.

A throw the override provokes in the loop, once `running` reads `false`, is
treated as shutdown, not reported as `DeviceCrash`. A device that does not
override `unblock!` has nothing to provoke a throw, so any throw from its loop
is a crash. A throw inside `unblock!` itself is logged as a warning. A loop
still blocked then holds the shutdown until the `join_timeout` of its
[`Simulation`](@ref). The simulation then abandons the task and reports
`DeviceJoinTimeout`.
"""
unblock!(::AbstractDevice) = nothing

# Design: §11.6, §12.4, Appendix C, D-102, D-366, D-538, D-539, D-540.
# This fallback is unreachable, but `check_device` (roster.jl) compares with it
# through `which` to find a device with no `loop` method of its own.
"""
    loop(dev::AbstractDevice, handle) -> Any

Run the [device](@ref g-device)'s own body on its task for one run, the one
function every device must define.

A device type defines `loop(dev::MyDevice, handle)`. Each `run!` or `replay!`
calls it once, on a task of its own, after every device's [`init!`](@ref) has
finished, except for a device whose `init!` threw. The call passes the
[`DeviceHandle`](@ref) that [`attach!`](@ref) returned.

The body reads, waits and stages through the handle. It loops while
[`running`](@ref) returns `true`, checking it between blocking calls. The
[snapshot](@ref g-snapshot) [`latest`](@ref) and [`wait_next_snapshot`](@ref)
return is the handle's own, rewritten at each of those calls, so the body
hands `copy(snapshot)` to any other task it reads on. Each
blocking call must be one a stop can interrupt.
[`wait_next_snapshot`](@ref) returns at a stop, and [`unblock!`](@ref) makes the
device's own blocking calls return.

Each call on the handle is a point where Julia's garbage collector may run. A
collection waits until every thread reaches such a point. A stretch of the body
that makes no call on the handle, and neither allocates nor waits, may
therefore delay every collection in the process by its length. A loop that
calls `running` in every pass never holds a collection back for good.

Whenever the body returns or throws, the framework runs [`shutdown!`](@ref). If
the attachment set [`should_abort`](@ref g-should_abort), the body's end, by
return or by throw, also requests a stop.

A throw is reported as `DeviceCrash` into the device's
[diagnostic cell](@ref g-diagnostic-cell). The run goes on without the device's
task. A device that overrides `unblock!` may throw once `running` reads `false`,
and that throw counts as shutdown, not a crash. An
[interrupt](@ref g-operator-interrupt) inside the body is a stop, not a crash.

`attach!` refuses a device with no `loop` method of its own as
`DeviceContractMismatch`. A method may narrow `handle` on the type of the
[binding](@ref g-binding) alone, as in
`loop(dev::MyDevice, handle::DeviceHandle{<:MyBinding})`. A method narrowed on
another parameter of the handle's type does not count as the device's own.
"""
loop(dev::AbstractDevice, handle) =
    throw(InternalInvariant("unreachable: attach! refuses a device with no loop method"))

# --- the handle primitives (§11.6) ---------------------------------------------

# Design: §11.6, §11.8, §12.2, §12.4, D-539.
# The primitives store the heartbeat through `_beat!`, so a device blocked in
# none of them reads as alive. `binding`, `stop!` and `peek` store none of their
# own and call `GC.safepoint()`. A new call does one or the other.
"""
    running(handle::DeviceHandle) -> Bool

Return `true` from after every [device](@ref g-device)'s `init!` until `run!` or
`replay!` stops, and `false` otherwise.

A device's [`loop`](@ref) checks `running(handle)` between its blocking calls,
and returns once it reads `false`. It turns `false` only after the run's final
[snapshot](@ref g-snapshot) is published, so a loop that reads `false` may still
read a complete final snapshot.

Each call refreshes the device's [heartbeat](@ref g-heartbeat), as
[`latest`](@ref), [`pending`](@ref), [`stage!`](@ref), [`gather`](@ref),
[`report!`](@ref) and [`wait_next_snapshot`](@ref) do. A loop that makes these
calls needs no separate liveness signal.
"""
running(handle::DeviceHandle) =
    (_beat!(handle.diag_cell); !(@atomic handle.control.stopped))

# Design: §11.6, §12.1, §12.4, D-203, D-539.
"""
    stop!(handle::DeviceHandle) -> Nothing

Request a stop of the running loop, issued by the [device](@ref g-device), from
any task.

`stop!` sets the [stop word](@ref g-stop-word), with the device's
[roster](@ref g-roster) label as the issuer. The [frame](@ref g-frame) in flight
completes and publishes. The loop then sees the word at the next frame top and
shuts the run down, with no further [boundary](@ref g-boundary). The source of
the [termination record](@ref g-termination-record) is then a
`ControlRequestedStop` naming the device. The calling code issues the same stop
with `stop!(sim)`.

The first issuer wins, so a later stop changes nothing. On a `stopped`
simulation `stop!` has no effect. A stop issued while `initialized` ends the
next `step!` at once, and `run!` drops it.
"""
stop!(handle::DeviceHandle) = (GC.safepoint(); _request_stop!(handle.control, handle.who))

# Design: §11.6, D-539.
"""
    binding(handle::DeviceHandle) -> AbstractBinding

Return the [binding](@ref g-binding) the [device](@ref g-device) was attached
under.

The binding is an argument of [`attach!`](@ref), never a field of the device. A
device's [`loop`](@ref) reads it here to map its data, as in
`stage!(handle, map_input(datum, binding(handle))...)`. The framework never
calls [`map_input`](@ref) or [`map_output`](@ref) itself. They are the loop's
own calls.
"""
binding(handle::DeviceHandle) = (GC.safepoint(); handle.b)

# Design: §11.2, §11.6, D-540.
"""
    latest(handle::DeviceHandle) -> Snapshot or nothing

Return the handle's [snapshot](@ref g-snapshot), filled with the most recently
published one, or `nothing` before anything is published.

The handle owns one snapshot, and every call returns that same object. A call
copies the newest publication into it, so a snapshot kept from an earlier call
holds the newest boundary too. To keep a boundary longer, or to read it on
another task, take `copy(snapshot)`. To block until a newer one is published,
use [`wait_next_snapshot`](@ref).
"""
latest(handle::DeviceHandle) =
    (_beat!(handle.diag_cell); take_snapshot!(handle.snapshot, handle.hazard, handle.published))

# Design: §11.4, §11.7, D-244.
"""
    pending(handle::DeviceHandle, slot::Int) -> Some or nothing

Return the [device](@ref g-device)'s own staged value at `slot`, wrapped in
`Some`, or `nothing` when none is pending.

`slot` is a [face](@ref g-face)'s position in the device's
[claim](@ref g-claim), as the `slot` field of a view from [`port_views`](@ref)
gives it.

The read removes nothing. The value stays in the
[staging cell](@ref g-staging-cell) until the next [frame top](@ref g-frame)
[drains](@ref g-drain) it. `Some` keeps "nothing pending" apart from a pending
value that is itself `nothing`. As a read, `pending` stays legal after
[`detach!`](@ref).

A read waits out a `stage!` in flight on another task. A frame top that meets
a read in progress leaves the device's pending writes to the next frame top.
"""
function pending(handle::DeviceHandle, slot::Int)
    _beat!(handle.diag_cell)
    _pending_slot(handle.writer, slot)
end

# Design: §11.4, §11.7.
# Waits out a stage in flight, which would tear the read, and throws on a bad slot
# before the take. A take that finds the slot's bit clear allocates nothing; one that
# finds it set takes again, to copy into a buffer made in between (see `_loaded`).
"""The staged value at `slot` wrapped in `Some`, or `nothing`."""
function _pending_slot(@nospecialize(writer::Writer), slot::Int)
    declared = writer.types[slot]
    cell = writer.cell
    values_type, values_at, mask_at, _ = _batch_layout(cell)
    bit_at, value_at = mask_at + slot - 1, values_at + Int(fieldoffset(values_type, slot))
    value_size = UInt(sizeof(declared)::Int)
    _copy_slot!(cell, bit_at, value_at, Ptr{UInt8}(C_NULL), value_size) || return nothing
    value_bytes = Vector{UInt8}(undef, value_size)
    GC.@preserve value_bytes begin
        _copy_slot!(cell, bit_at, value_at, pointer(value_bytes), value_size) || return nothing
        Some(_loaded(declared, Ref(pointer(value_bytes))))
    end
end

"""Whether the slot whose mask byte is at `bit_at` holds a value, copied to `destination` unless null."""
function _copy_slot!(@nospecialize(cell::StagingCell), bit_at::Int, value_at::Int,
                     destination::Ptr{UInt8}, value_size::UInt)
    GC.@preserve cell begin
        _wait_pending!(cell) || return false
        address = _cell_address(cell)
        staged = unsafe_load(address + bit_at) != 0x00
        staged && destination != C_NULL && unsafe_copyto!(destination, address + value_at, value_size)
        _leave!(cell, CELL_PENDING)
        staged
    end
end

# Design: §11.4, §11.6, §12.7, D-244, D-451.
"""
    stage!(handle::DeviceHandle, writes::Pair...) -> Nothing

Stage a [batch](@ref g-batch) of [root-input](@ref g-root-input) writes through
the [device](@ref g-device)'s handle, from any task at any moment.

Each write is a `"face" => value` pair naming a root input inside the device's
[claim](@ref g-claim). The pairs form one batch. The batch waits in the device's
[staging cell](@ref g-staging-cell) and is applied at the top of the next
[frame](@ref g-frame). A call that opens a run drops it silently. Under the
`:replay` [input mode](@ref g-input-mode) the frame top discards it, and a
batch that lands during an advance after its last frame top is discarded as
that advance ends. Batches merge, the newest value winning per
[face](@ref g-face), so a face not staged again keeps its pending value. A loop
usually stages what [`map_input`](@ref) returns. The calling code stages
through the [harness writer](@ref g-harness-writer) with `stage!(sim, …)`.

A frame top that meets a call in flight leaves the device's pending writes to
the next frame top. A call allocates nothing when each value already has its
face's type. A value that must convert, such as an `Int` for a `Float64` face,
allocates, and so does a call with a discarded write.

A face outside the claim is discarded as `OutOfClaimEntry`, which names the
device that claims it, if any. A value that does not convert to the face's type
is discarded as `EntryTypeMismatch`. The rest of the batch stands. The findings
go to the device's [diagnostic cell](@ref g-diagnostic-cell), not to the caller.
After [`detach!`](@ref), the call is refused as `DeviceContractMismatch`.
"""
function stage!(handle::DeviceHandle, writes::Vararg{Pair,N}) where {N}
    _assert_attached(handle)
    _beat!(handle.diag_cell)
    stage_writes!(handle.writer, writes, handle.claimedby, handle.diag_cell, handle.who, nothing)
    nothing
end

# Design: §11.2, §11.6, §12.3.
"""
    gather(handle::DeviceHandle, snapshot::Snapshot) -> NamedTuple

Return the [binding](@ref g-binding)'s [read set](@ref g-read-set) gathered from
a [snapshot](@ref g-snapshot), as the labeled `NamedTuple`
[`map_output`](@ref) receives.

The binding's [`reads`](@ref) returns the read set, which is resolved once, at
[`attach!`](@ref). `gather` runs it over the snapshot. The loop idiom is
`send(dev.socket, map_output(gather(handle, snapshot), binding(handle)))`, on
the [device](@ref g-device)'s own task, against the snapshot
[`wait_next_snapshot`](@ref) returned.

On a handle whose binding declares no output side, the call is refused as
`DeviceContractMismatch`.
"""
function gather(handle::DeviceHandle, snapshot::Snapshot)
    _beat!(handle.diag_cell)
    handle.gatherer === nothing && throw(DiagnosticError(
        DeviceContractMismatch(device = handle.who, reason = :no_output_side)))
    gather_reads(handle.gatherer, snapshot)
end

# Design: §11.6, §11.8.
"""
    report!(handle::DeviceHandle, occurrence::MalformedDatum) -> Nothing

Report a [malformed datum](@ref g-bad-datum) into the
[device](@ref g-device)'s [diagnostic cell](@ref g-diagnostic-cell), and let the
loop continue.

A device's [`loop`](@ref) calls it after catching its own parser error. The
pattern is catch, stage nothing, report, continue.

The report lands in the device's diagnostic cell. The next
[frame top](@ref g-frame) folds it into the
[framework status](@ref g-framework-status), attributed to the device. The run's
end collects whatever lands after the last frame top. The cell keeps 16 values
per frame and counts the excess by [kind](@ref g-kind).

`report!` is not a general diagnostics channel. [`MalformedDatum`](@ref) is the
one kind a device may report. Any other exception the loop lets escape reaches
the framework as a `DeviceCrash`, apart from the cases [`loop`](@ref) lists.
After [`detach!`](@ref), the call is refused as `DeviceContractMismatch`.
"""
report!(handle::DeviceHandle, occurrence::MalformedDatum) =
    (_assert_attached(handle); _beat!(handle.diag_cell);
     report_cell!(handle.diag_cell, occurrence))

# Design: §12.4.
# No attachment check and no heartbeat. The device did not run or has just
# died, and a beat would claim life.
report!(entry::RosterEntry, occurrence::DeviceCrash) =
    report_cell!(_handle(entry).diag_cell, occurrence)

# Design: §12.3, D-540.
# The predicate re-tests `stopped` at every wake. Shutdown relies on it, since
# its tail step (2) wakes every waiter.
"""
    wait_next_snapshot(handle::DeviceHandle) -> Snapshot or nothing

Block until an unseen [boundary](@ref g-boundary) is published or `running`
reads `false`, then return the handle's [snapshot](@ref g-snapshot), filled
with the latest one.

The snapshot returned is the same object [`latest`](@ref) returns, and holds
at least the publication that woke the wait.
Beyond it the newest wins, so a slow consumer skips boundaries and always
receives the current one. A stop wakes the wait too, so the
[device](@ref g-device)'s [`loop`](@ref) checks [`running`](@ref) after it
returns, as after any blocking call. The call returns `nothing` only where
[`latest`](@ref) does, before anything is published.
"""
function wait_next_snapshot(handle::DeviceHandle)
    _beat!(handle.diag_cell)
    control = handle.control
    lock(control.wake)
    try
        while control.counter <= handle.last_seen && !(@atomic control.stopped)
            wait(control.wake)
        end
        handle.last_seen = control.counter
    finally
        unlock(control.wake)
    end
    snapshot = latest(handle)
    snapshot === nothing || (handle.last_seen = max(handle.last_seen, snapshot.counter))
    snapshot
end

# --- the panel kit (§11.7, D-270) ----------------------------------------------

# Design: §11.7, Appendix B.
"""
    PortView

The view of one [port](@ref g-port) for one run, with its source, its writer
and whether the [device](@ref g-device) commands it.

[`port_views`](@ref) returns a table of them, one per port of the build, settled
at the `port_views` call. [`peek`](@ref) and [`incumbent_status`](@ref) take
one. Each view holds these fields, beside the source's address that `peek`
reads.

- `path` and `port`: the port the view describes.
- `source`: the output or [root input](@ref g-root-input) that ultimately feeds
  an input [face](@ref g-face), or the port itself for an output, as
  `(path, port)`, with `("", face)` also naming a root input.
- `live`: `true` when the source is a root input inside the device's
  [claim](@ref g-claim), so the device commands the port.
- `slot`: that root input's position in the claim, as [`pending`](@ref) takes
  it, or `0` when the view is not live.
- `incumbent`: the writer of the root input that drives the port, as this
  device's name when live, another device's name, `"harness"` for a face no
  device claims, or `""` when no root input drives it.
"""
struct PortView
    path::String
    port::Symbol
    source::Tuple{String,Symbol}
    live::Bool
    slot::Int
    addr::CellAddr
    incumbent::String
end

# Design: §11.7, D-270, D-315.
"""
    port_views(handle::DeviceHandle) -> Dict{Tuple{String,Symbol},PortView}

Return the [device](@ref g-device)'s table of port views, one per
[port](@ref g-port) of the build, keyed by `(path, port)`.

Each view is a [`PortView`](@ref). It records the port's source, whether the
device commands it, and who writes it otherwise.

The table holds one view per input [face](@ref g-face) at every level, which
covers the [root inputs](@ref g-root-input) and both ends of every wire. It also
holds one per produced output, which covers each
[component](@ref g-component)'s outputs and every exported output face, the
root's included.

An input face's source is the output or root input that ultimately feeds it, so
an [assembly](@ref g-assembly)'s input face shares its source with the ports
behind it. A root input and a produced output are their own sources.

A GUI device's loop calls `port_views` once, at its top, after the run has fixed
the [roster](@ref g-roster). [`peek`](@ref) and [`incumbent_status`](@ref) read
a view and a [snapshot](@ref g-snapshot).
"""
function port_views(handle::DeviceHandle)
    faces = handle.writer.faces
    addr = handle.layout.addr
    root_inputs = Symbol[f for (f, _) in handle.layout.root_inputs]
    function view_of(path, port_name, source)
        (producer_path, face) = source
        live = producer_path == "" && face in faces
        # The empty path also holds the root's exported outputs, which no writer drives.
        incumbent = live ? handle.who :
                    producer_path == "" && face in root_inputs ?
                    something(face_incumbent(handle.claimedby, face), "harness") : ""
        PortView(path, port_name, source, live, live ? findfirst(==(face), faces) : 0,
                 addr[source], incumbent)
    end
    views = Dict{Tuple{String,Symbol},PortView}()
    structure = handle.structure
    # A level's own input faces are the producers carrying its path, and every
    # consumer not carrying it is a child's input face.
    level_inputs = Tuple{String,Symbol}[("", face) for face in structure.root_inputs]
    for level in structure.levels, (producer, consumer) in level.wires
        first(producer) == level.path && push!(level_inputs, producer)
        first(consumer) == level.path || push!(level_inputs, consumer)
    end
    for (path, port_name) in level_inputs
        views[(path, port_name)] =
            view_of(path, port_name, terminal_producer(structure, (path, port_name)))
    end
    for key in keys(addr)
        (path, port_name) = key
        path == "" && port_name in root_inputs && continue
        views[key] = view_of(path, port_name, key)
    end
    views
end

# Design: §11.6, §11.7, D-270, D-539.
"""
    peek(view::PortView, handle::DeviceHandle, snapshot::Snapshot) -> Any

Return the value a widget shows for a [port](@ref g-port), the
[device](@ref g-device)'s own pending write if any, else the
[snapshot](@ref g-snapshot)'s.

A [live view](@ref g-derived-liveness) shows the device's own staged value, read
with [`pending`](@ref), while one is pending. Otherwise it shows the source's
value in the snapshot. A view that is not live reads the snapshot alone. Between
a [frame](@ref g-frame)'s [drain](@ref g-drain) and its publication, a view
shows the previous snapshot's value.
"""
function peek(view::PortView, handle::DeviceHandle, snapshot::Snapshot)
    GC.safepoint()
    if view.live
        staged = pending(handle, view.slot)
        staged === nothing || return something(staged)
    end
    gather_cell(snapshot.table, view.addr)
end

# Design: §11.7, §11.8, §12.2.
"""
    incumbent_status(view::PortView, snapshot::Snapshot) -> WriterStatus or nothing

Return the status record of the writer that drives a view's [port](@ref g-port),
or `nothing` when no writer does.

The record is the incumbent's entry in the [snapshot](@ref g-snapshot)'s
[framework status](@ref g-framework-status), found by the view's `incumbent`
name. Read it with [`orphaned`](@ref), true when the incumbent's task returned
or crashed. [`stale`](@ref) is true when its [heartbeat](@ref g-heartbeat) has
gone silent.
"""
function incumbent_status(view::PortView, snapshot::Snapshot)
    isempty(view.incumbent) && return nothing
    i = findfirst(w -> w.who == view.incumbent, snapshot.status.writers)
    i === nothing ? nothing : snapshot.status.writers[i]
end

# Design: §11.7, §12.2.
"""
    orphaned(record::WriterStatus) -> Bool

Return `true` when the record's [device](@ref g-device) has no live task inside
`run!` or `replay!`.

A device is orphaned when its loop returned or crashed, or its [`init!`](@ref)
threw. A later record's `DeviceCrash` count tells a crash from a return, since
the count lands at the next [frame top](@ref g-frame). Outside `run!` and
`replay!` a device has no task and is not orphaned. The records of the
[harness writer](@ref g-harness-writer) and of the loop are never orphaned.
"""
orphaned(record::WriterStatus) = record.task_state === :done

# --- the wrapper and the spawn (§11.6, §12.4) -----------------------------------

# Design: §11.6, §12.4, D-268.
"""Run the device's `shutdown!`, logging a throw and forwarding an interrupt as a stop."""
function _shutdown!(entry::RosterEntry)
    try
        shutdown!(entry.dev)
    catch err
        if err isa InterruptException
            @warn "shutdown! of $(_who(entry)) was interrupted; its resources may leak (§11.6, §12.4)"
            _request_stop!(entry.handle.control, :interrupt)
        else
            @warn "shutdown! of $(_who(entry)) threw; its resources may leak (§11.6)" #=
                =# exception = (err, catch_backtrace())
        end
    end
    nothing
end

"""Whether `dev` has an `unblock!` method of its own."""
_unblocks(dev::AbstractDevice) =
    which(unblock!, Tuple{typeof(dev)}) !== which(unblock!, Tuple{AbstractDevice})

# Design: §11.6, §11.8, §12.2, §12.4.
"""
Run the entry's `loop`, report a crash as `DeviceCrash` instead of throwing,
and run `shutdown!` and the abort check on every exit.
"""
function _wrap(entry::RosterEntry)
    try
        loop(entry.dev, entry.handle)
    catch err
        if err isa InterruptException
            # The operator's stop, forwarded and never a crash (§11.6, D-132).
            _request_stop!(entry.handle.control, :interrupt)
        else
            # A throw an override of `unblock!` provoked is shutdown (§12.4(3)).
            unblocked = (@atomic entry.handle.control.stopped) && _unblocks(entry.dev)
            unblocked || report!(entry, DeviceCrash(err, entry.should_abort))
        end
    finally
        _shutdown!(entry)
        entry.should_abort && stop!(entry.handle)
    end
    nothing
end

# Design: §12.4.
# `last_seen` is refreshed before the spawn, so a run's first wait observes that
# run's boundaries.
"""Spawn one task per entry running `_wrap`, and return the tasks."""
function _spawn!(entries::Vector{RosterEntry})
    for entry in entries
        entry.handle.last_seen = entry.handle.control.counter
    end
    [Threads.@spawn _wrap(entry) for entry in entries]
end
