# The device contract (§11.1, §11.6). The file holds the handle, the four
# authoring functions, the handle primitives, the panel kit (§11.7, D-270), and
# the wrapper and spawn of the device tasks. The control plane the handle reads
# is control.jl's (§12.3), and the run bracket around the spawn is sim.jl's
# (§12.4). Nothing here names a `Simulation`, so the file precedes sim.jl.

# Design: §11.2, §11.6, §11.7, §12.3, §12.4, D-244, D-261, D-270, D-537, D-540,
# D-571.
# `B` makes `binding(handle)` type-stable, `G` the gather, and `ST` the
# snapshot `latest` and `wait_next_snapshot` fill. One task at a time takes on a
# handle, since a take rewrites `snapshot`.
"""
    DeviceHandle

The one object every attached [device](@ref g-device) receives, carrying what
the device may read, stage and control.

[`attach!`](@ref) returns the handle, and the framework passes the same handle
to the device's [`loop`](@ref) on the device's own task.

- Read: [`latest`](@ref) and [`wait_next_snapshot`](@ref) return the handle's
  own [snapshot](@ref g-snapshot), filled with the newest publication, and
  [`gather`](@ref) runs the [binding](@ref g-binding)'s reads over one.
- Stage: [`stage!`](@ref) writes [root inputs](@ref g-root-input) inside the
  device's [claim](@ref g-claim). [`report!`](@ref) reports a
  [malformed datum](@ref g-bad-datum).
- Control: [`running`](@ref) says whether `run!` goes on, and
  [`stop!`](@ref) requests a stop.
- Configuration: [`binding`](@ref) returns the attachment's binding, for the
  loop's [`map_input`](@ref) and [`map_output`](@ref) calls. A GUI device passes
  the handle to [`port_views`](@ref) to learn which [ports](@ref g-port) it
  commands.

The handle's reads rewrite its one snapshot, so they are called from one task
at a time. A device that reads on a second task hands it `copy(snapshot)`.

A handle acts on no run after [`detach!`](@ref), nor while a task of its device
is left over from an earlier run, one the `join_timeout` abandoned. Its calls
then behave so.

- `running` reads `false`, and `wait_next_snapshot` returns at once.
- `stage!`, `report!` and `stop!` are refused as `DeviceContractMismatch`.
- The other reads stay legal.

An abandoned device's handle acts again once the old task has ended.
"""
mutable struct DeviceHandle{B<:AbstractBinding,G<:Union{Nothing,BindingReader},ST<:SignalTable}
    const b::B
    const writer::Writer
    const claimedby::ClaimIndex                 # the plane's exclusivity index, by reference
    const control::Control
    const published::Published{ST}
    const hazard::HazardSlot{ST}                # names the pooled snapshot a take copies
    const snapshot::Snapshot{ST}                # the one a take fills and returns
    const gatherer::G                           # the compiled reads; nothing without an output side
    const structure::Structure                  # the build's rows, for the panel kit's bake (§11.7, D-270)
    const layout::Layout                        # the nominal activation's addresses, likewise
    last_seen::Int
    @atomic detached::Bool                      # set by detach! (D-244)
    @atomic abandoned::Union{Nothing,Task}      # the task a join timeout left behind, done or not
end

# Design: §11.6, §12.4, D-571.
# The task's own state answers, so nothing resets the field.
"""Whether a task of an earlier run still holds the handle's device."""
function _abandoned(handle::DeviceHandle)
    task = @atomic :acquire handle.abandoned
    task !== nothing && !istaskdone(task)
end

# Design: §11.6, §12.4, D-244, D-571.
# `stopped` is read first. The run that abandons a task names it in the handle ahead
# of the next run's `stopped = false`, so an old task that reads that finds its name.
"""Whether the handle acts on no run, its own being over or itself revoked."""
_ended(handle::DeviceHandle) =
    (@atomic handle.control.stopped) || (@atomic :acquire handle.detached) || _abandoned(handle)

# Design: §11.6, D-244, D-571.
function _assert_effective(handle::DeviceHandle)
    (@atomic :acquire handle.detached) && _refuse_device(handle.writer.who, :detached,
        " was detached — its handle acts on no run, and rebinding is spelled `attach!` " *
        "(§11.6, D-244)")
    _abandoned(handle) && _refuse_device(handle.writer.who, :abandoned,
        " has a task from an earlier run still alive — its handle acts on no run until " *
        "that task ends (§11.6, §12.4)")
    nothing
end

# --- the authoring contract (§11.6) --------------------------------------------

# Design: §11.6, §12.4, §12.4(3), Appendix C, D-366, D-567, D-569.
"""
    init!(dev::AbstractDevice) -> Nothing

Initialize the [device](@ref g-device)'s resources at the start of each run,
before the device's task starts.

`init!` is one of a device's three optional hooks, beside [`shutdown!`](@ref)
and [`unblock!`](@ref). It acquires what the run needs, such as a socket or a
file. The default does nothing.

[`run!`](@ref) calls it on the [calling task](@ref g-calling-task), once per
attached device, in attachment order, before any device's [`loop`](@ref) starts.
It skips a device that a task of an earlier run still holds.

A throw inside `init!` is reported as `DeviceCrash` into the device's
[diagnostic cell](@ref g-diagnostic-cell) and logged as a warning. `shutdown!`
then runs on the partially initialized device, so `init!` need not clean up after
itself. A device attached as [`required`](@ref g-required), as by default, stops
the run before its first [step](@ref g-step). With `required = false` the run
goes on without the device.
"""
init!(::AbstractDevice) = nothing

# Design: §11.6, §12.4, D-138, D-268, D-372, D-567.
"""
    shutdown!(dev::AbstractDevice) -> Nothing

Release the [device](@ref g-device)'s resources once its loop has returned or
thrown, or once its `init!` has thrown.

`shutdown!` is one of a device's three optional hooks, beside [`init!`](@ref)
and [`unblock!`](@ref). The default does nothing. It runs on the device's own
task after its [`loop`](@ref), and on the [calling task](@ref g-calling-task)
after an `init!` that threw.

Close only what is open. `shutdown!` can meet a partially initialized device, and
an [interrupt](@ref g-operator-interrupt) at the wrong moment can call it twice,
or with no `init!` before it.

After a `loop`, its time counts toward the `join_timeout` of the
[`Simulation`](@ref), as [`unblock!`](@ref) explains.

A throw inside `shutdown!` is reported as `DeviceHookFailure` into the device's
[diagnostic cell](@ref g-diagnostic-cell) and logged as a warning, and so is an
interrupt that cuts it. The device's resources may then leak, and its hardware
may be out of its safe state. The run, or its shutdown, goes on.
"""
shutdown!(::AbstractDevice) = nothing

# Design: §11.6, §12.4, §12.4(3), D-402, D-567, D-602, D-603.
# `_unblocks` compares with this default through `which` to find an override.
"""
    unblock!(dev::AbstractDevice) -> Nothing

Make the [device](@ref g-device)'s loop return from its own blocking call once
[`running`](@ref) reads `false`.

`unblock!` is one of a device's three optional hooks, beside [`init!`](@ref) and
[`shutdown!`](@ref). The default does nothing. Define it for a device whose
[`loop`](@ref) blocks in a call of its own, such as a socket read, to make that
call return, for example by closing the socket it reads from. A loop that blocks only
in [`wait_next_snapshot`](@ref) needs none, since a stop wakes that wait.

Never close what the loop sends on. A loop that the stop has just woken may still be
sending the final [snapshot](@ref g-snapshot), and closing its socket cuts that send
with no report. A device that only sends needs no `unblock!`. One that also reads
from a second socket closes that one here.

A device that reads and sends on one connection, such as a WebSocket, needs no
`unblock!` either. Its `loop` sends, and a task that the loop starts reads. The loop
closes the connection after its last send, which ends the read, and then waits for that
task. The read may throw as the connection closes. The task catches that, since the
throw is otherwise a `DeviceCrash`. A read with a timeout that checks `running` needs
no such close.

The framework calls `unblock!` as the run shuts down, after the final
snapshot is published. The call runs on the task that advances
the simulation, not on the device's, and no timeout bounds it, so it must return
promptly. It can come after the device's `shutdown!`, where the loop ended earlier
in the run, or at the same time as it. Close only what is open, and guard a
resource that both hooks close.

A device still busy in its loop or its `shutdown!` then holds the shutdown for up
to the `join_timeout` of its [`Simulation`](@ref). Past that, the simulation
abandons the task and reports `DeviceJoinTimeout`. While that task lives,
[`run!`](@ref) leaves the device out.

A throw from the loop once `running` reads `false` counts as shutdown where the
device defines `unblock!`, and is a `DeviceCrash` where it does not. A throw
inside `unblock!` itself is reported as `DeviceHookFailure` into the device's
[diagnostic cell](@ref g-diagnostic-cell) and logged as a warning.
"""
unblock!(::AbstractDevice) = nothing

# Design: §11.6, §12.4, Appendix C, D-102, D-366, D-538, D-539, D-540, D-567,
# D-569.
# This fallback is unreachable, but `check_device` (roster.jl) compares with it
# through `which` to find a device with no `loop` method of its own.
"""
    loop(dev::AbstractDevice, handle) -> Any

Run the [device](@ref g-device)'s own body on its task for one run, the one
function every device must define.

Each [`run!`](@ref) calls it once, on a task of its own, after every device's
[`init!`](@ref) has finished. A device whose `init!` threw, or that the run
leaves out, gets no call. `handle` is the [`DeviceHandle`](@ref) that
[`attach!`](@ref) returned. The body waits, reads and stages through it for as
long as [`running`](@ref) returns `true`. Here `poll` stands for the device's own
read.

```julia
function loop(dev::Joystick, handle)
    while running(handle)
        stage!(handle, map_input(poll(dev), binding(handle))...)
        sleep(dev.period)
    end
end
```

The framework cannot check these rules, and the body keeps them.

- Keep each blocking call short, or make it one a stop can interrupt, and check
  `running` after it. [`wait_next_snapshot`](@ref) returns at a stop, and
  [`unblock!`](@ref) makes the device's own blocking calls return.
- Hand `copy(snapshot)` to any other task that reads. The
  [snapshot](@ref g-snapshot) that [`latest`](@ref) and `wait_next_snapshot`
  return is the handle's own, rewritten at each of those calls.
- End every task the body starts before the body returns. One left running can
  reach a later run.
- Call the handle often. A stretch that makes no call on it, and neither
  allocates nor waits, can hold back Julia's garbage collector and stall every
  thread of the process until it ends.

When the body returns or throws, the framework runs [`shutdown!`](@ref) on the
same task. A device attached as [`required`](@ref g-required), as by default, then
stops the run. With `required = false` the run goes on without the device.

A throw is reported as `DeviceCrash` into the device's
[diagnostic cell](@ref g-diagnostic-cell) and logged as a warning. Two throws are
not crashes. An [interrupt](@ref g-operator-interrupt) inside the body is a stop.
A throw once `running` reads `false` counts as shutdown where the device defines
`unblock!`.

`attach!` refuses a device with no `loop` method of its own as
`DeviceContractMismatch`. A method may narrow `handle` on the type of the
[binding](@ref g-binding) alone, as in
`loop(dev::MyDevice, handle::DeviceHandle{<:MyBinding})`. One narrowed on another
parameter of the handle's type does not count.
"""
loop(dev::AbstractDevice, handle) =
    throw(InternalInvariant("unreachable: attach! refuses a device with no loop method"))

# --- the handle primitives (§11.6) ---------------------------------------------

# Design: §11.6, §11.8, §12.2, §12.4, D-539.
# The primitives store the heartbeat through `_beat!`, so a device blocked in
# none of them reads as alive. `binding` and `stop!` store none of their own and
# call `GC.safepoint()`. A new call does one or the other.
"""
    running(handle::DeviceHandle) -> Bool

Return `true` from after every [device](@ref g-device)'s `init!` until `run!`
stops, and `false` otherwise.

A device's [`loop`](@ref) checks `running(handle)` between its blocking calls,
and returns once it reads `false`. It turns `false` only after the run's final
[snapshot](@ref g-snapshot) is published, so a loop that reads `false` may still
read a complete final snapshot. It reads `false` too on a handle that acts on no run
(see [`DeviceHandle`](@ref)).

Each call refreshes the device's [heartbeat](@ref g-heartbeat), as
[`latest`](@ref), [`stage!`](@ref), [`gather`](@ref), [`report!`](@ref) and
[`wait_next_snapshot`](@ref) do. A loop that makes these calls needs no separate
liveness signal.
"""
running(handle::DeviceHandle) =
    (_beat!(handle.writer.diag); !_ended(handle))

# Design: §11.6, §12.1, §12.4, D-203, D-539.
"""
    stop!(handle::DeviceHandle) -> Nothing

Request a stop of the running loop, issued by the [device](@ref g-device), from
any task.

`stop!` sets the [stop word](@ref g-stop-word), with the device's
[roster](@ref g-roster) label as the issuer. The [step](@ref g-step) in flight
completes and publishes. The loop then sees the word at the next step's start and
shuts the run down, with no further [boundary](@ref g-boundary). The source of
the [termination record](@ref g-termination-record) is then a
`ControlRequestedStop` naming the device. The calling code issues the same stop
with `stop!(sim)`.

The first issuer wins, so a later stop changes nothing. On a `stopped`
simulation `stop!` has no effect. A stop issued while `initialized` ends the
next `step!` at once, and `run!` drops it. On a handle that acts on no run (see
[`DeviceHandle`](@ref)), the call is refused as `DeviceContractMismatch`.
"""
stop!(handle::DeviceHandle) =
    (GC.safepoint(); _assert_effective(handle); _request_stop!(handle.control, ControlRequestedStop(handle.writer.who)))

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
    (_beat!(handle.writer.diag); take_snapshot!(handle.snapshot, handle.hazard, handle.published))

# Design: §9.8, §11.4, §11.6, §12.7, D-244, D-451, D-546.
"""
    stage!(handle::DeviceHandle, writes::Pair...) -> Nothing

Stage a [batch](@ref g-batch) of [root-input](@ref g-root-input) writes through
the [device](@ref g-device)'s handle, from any task at any moment.

Each write is a `"face" => value` pair naming a root input inside the device's
[claim](@ref g-claim). A loop usually stages what [`map_input`](@ref) returns, as
in `stage!(handle, map_input(datum, binding(handle))...)`.

The pairs of one call are applied together, at the start of the next
[step](@ref g-step). A start that meets a call in flight leaves them to the one
after. Batches that wait merge, the newest value winning per
[face](@ref g-face), so a face not staged again keeps its pending value.

Each value must be exactly of its face's declared type, since `stage!` never
converts. A `Float64` face takes `1.0` and never `1`, so a loop whose parser may
return an `Int` stages `"face" => Float64(value)`. The pair's own type must name
the value's type, so the pairs of a `Dict{String,Any}` are rebuilt from their
values, as in `(k => v for (k, v) in dict)...`.

A write that does not stand is discarded with no throw, and the rest of the batch
stands. Look for the finding in the device's
[diagnostic cell](@ref g-diagnostic-cell), which its [`WriterStatus`](@ref)
shows.

- A face outside the claim is an `OutOfClaimEntry`, which names the device that
  claims it, if any.
- A pair that does not name its face's type is an `EntryTypeMismatch`.

A whole batch can be dropped too. A call that opens a run drops what is waiting,
silently. In the `:replay` [input mode](@ref g-input-mode) the recording feeds the
model, and every batch is discarded with a `ReplayDiscardedStaging` warning.

On a handle that acts on no run (see [`DeviceHandle`](@ref)), the call is refused
as `DeviceContractMismatch`. The calling code stages through the
[harness writer](@ref g-harness-writer) with `stage!(sim, …)`.
"""
function stage!(handle::DeviceHandle, writes::Vararg{Pair,N}) where {N}
    _assert_effective(handle)
    _beat!(handle.writer.diag)
    stage_writes!(handle.writer, writes, handle.claimedby, nothing)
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
    _beat!(handle.writer.diag)
    handle.gatherer === nothing && _refuse_device(handle.writer.who, :no_output_side,
        "'s binding declares no output side — `gather` serves the compiled " *
        "`reads` enumeration (§11.6)")
    gather_reads(handle.gatherer, snapshot)
end

# Design: §11.6, §11.8.
"""
    report!(handle::DeviceHandle, occurrence::MalformedDatum) -> Nothing

Report a [malformed datum](@ref g-bad-datum) into the
[device](@ref g-device)'s [diagnostic cell](@ref g-diagnostic-cell), and let the
loop continue.

A device's [`loop`](@ref) calls it after catching its own parser error, as in
`report!(handle, MalformedDatum(err))`. The pattern is catch, stage nothing,
report, continue.

The report shows in the device's [`WriterStatus`](@ref) from the next
[step](@ref g-step)'s start, or in the
[termination record](@ref g-termination-record)'s residue past the last one. A
flood of them is safe, since the status keeps the first few of a step and counts
the rest.

[`MalformedDatum`](@ref) is the one kind a device may report. Any other exception
the loop lets escape reaches the framework as a `DeviceCrash`, apart from the
cases [`loop`](@ref) lists. On a handle that acts on no run (see
[`DeviceHandle`](@ref)), the call is refused as `DeviceContractMismatch`.
"""
report!(handle::DeviceHandle, occurrence::MalformedDatum) =
    (_assert_effective(handle); _beat!(handle.writer.diag);
     report_cell!(handle.writer.diag, occurrence))

# Design: §12.4.
# No attachment check and no heartbeat. The device did not run or has just
# died, and a beat would claim life.
report!(entry::RosterEntry, occurrence::Union{DeviceCrash,DeviceHookFailure,DeviceUnavailable}) =
    report_cell!(_handle(entry).writer.diag, occurrence)

# Design: §12.3, D-540.
# The predicate re-tests `_ended` at every wake. Shutdown relies on it, since
# its tail step (2) wakes every waiter.
"""
    wait_next_snapshot(handle::DeviceHandle) -> Snapshot or nothing

Block until an unseen [boundary](@ref g-boundary) is published or the run stops,
then return the handle's [snapshot](@ref g-snapshot).

The snapshot is the same object [`latest`](@ref) returns, filled with the newest
boundary. A slow consumer therefore skips boundaries and always receives the
current one. A run's first wait does not return for the snapshot the run started
from. Read that one with `latest`.

A stop wakes the wait too, so the [device](@ref g-device)'s [`loop`](@ref) checks
[`running`](@ref) after it returns, as after any blocking call. The call returns
`nothing` only where `latest` does, before anything is published.
"""
function wait_next_snapshot(handle::DeviceHandle)
    _beat!(handle.writer.diag)
    control = handle.control
    lock(control.wake)
    try
        while control.counter <= handle.last_seen && !_ended(handle)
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
at the `port_views` call. [`incumbent_status`](@ref) takes one, and
`signal(snapshot, view.source...)` reads the source's value off a
[snapshot](@ref g-snapshot). Each view holds these fields.

- `path` and `port`: the port the view describes.
- `source`: the output or [root input](@ref g-root-input) that ultimately feeds
  an input [face](@ref g-face), or the port itself for an output, as
  `(path, port)`, with `("", face)` also naming a root input.
- `live`: `true` when the source is a root input inside the device's
  [claim](@ref g-claim), so the device commands the port.
- `incumbent`: the writer of the root input that drives the port, as this
  device's name when live, another device's name, `"harness"` for a face no
  device claims, or `""` when no root input drives it.
"""
struct PortView
    path::String
    port::Symbol
    source::Tuple{String,Symbol}
    live::Bool
    incumbent::String
end

# Design: §11.7, D-270, D-555.
"""
    port_views(handle::DeviceHandle) -> Dict{Tuple{String,Symbol},PortView}

Return the [device](@ref g-device)'s table of port views, one per
[port](@ref g-port) of the build, keyed by `(path, port)`.

Each view is a [`PortView`](@ref). It records the port's source, whether the
device commands it, and who writes it otherwise.

The table covers the inputs and the outputs of every
[component](@ref g-component), [assemblies](@ref g-assembly) and the root
included. An input's source is the output or [root input](@ref g-root-input) that
ultimately feeds it, so an assembly's input [face](@ref g-face) shares its source
with the ports behind it. A root input and an output are their own sources.

A GUI device's loop calls `port_views` once, at its top. The
[roster](@ref g-roster) is fixed by then. A table built before a later
[`attach!`](@ref) can name the wrong writer. [`incumbent_status`](@ref) reads a
view and a [snapshot](@ref g-snapshot).
"""
function port_views(handle::DeviceHandle)
    faces = handle.writer.faces
    root_inputs = Symbol[f for (f, _) in handle.layout.root_inputs]
    function view_of(path, port_name, source)
        (producer_path, face) = source
        live = producer_path == "" && face in faces
        # The empty path also holds the root's exported outputs, which no writer drives.
        incumbent = live ? handle.writer.who :
                    producer_path == "" && face in root_inputs ?
                    something(face_incumbent(handle.claimedby, face), "harness") : ""
        PortView(path, port_name, source, live, incumbent)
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
    for key in keys(handle.layout.addr)
        (path, port_name) = key
        path == "" && port_name in root_inputs && continue
        views[key] = view_of(path, port_name, key)
    end
    views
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
`run!`.

A device is orphaned when its loop returned or crashed, its [`init!`](@ref) threw, or
the run left it out because a task of an earlier run still held it. A later record's
`DeviceCrash` count tells a crash from a return, since the count lands at the next
[step](@ref g-step)'s start. Outside `run!` a device has no task and is not
orphaned. The records of the [harness writer](@ref g-harness-writer) and of the
loop are never orphaned.
"""
orphaned(record::WriterStatus) = record.task_state === :done

# --- the wrapper and the spawn (§11.6, §12.4) -----------------------------------

# Design: §12.4.
# Called masked, so an interrupt during the dispatch or its compilation waits for
# the unmask and lands before `begun` counts. The hook's call is static, which
# leaves no safepoint between the count and the hook.
"""Run `hook` on `dev` with interrupts let in, counted in `begun` as it begins."""
_run_hook(hook, dev, begun::Ref{Int}) = (Base.sigatomic_end(); begun[] += 1; hook(dev); nothing)

# Design: §11.6, §12.4, D-268.
# Entered and left masked (see `_advance!`), so the caller settles the entry
# before another interrupt lands. One that lands ahead of the hook starts it over.
"""
Run the device's `shutdown!`, forwarding an interrupt as a stop, and return `nothing` or the
`DeviceHookFailure` with its backtrace.
"""
function _shutdown!(entry::RosterEntry)
    begun = Ref(0)
    try
        invokelatest(_run_hook, shutdown!, entry.dev, begun)      # (see `invoke_declaration`)
        nothing
    catch err
        caught = (DeviceHookFailure(:shutdown!, err), catch_backtrace())
        if err isa InterruptException
            _request_stop!(entry.handle.control, ControlRequestedStop(:interrupt))
            begun[] == 0 && return _shutdown!(entry)
        end
        caught
    end
end

# Design: §12.4(3).
# Entered and left masked, as `_shutdown!` is.
"""Run the device's `unblock!`, counted in `begun`, reporting a throw and passing an interrupt on."""
function _unblock!(entry::RosterEntry, begun::Ref{Int})
    try
        invokelatest(_run_hook, unblock!, entry.dev, begun)
    catch err
        err isa InterruptException && rethrow()
        report!(entry, DeviceHookFailure(:unblock!, err))
    end
    nothing
end

"""Whether `dev` has an `unblock!` method of its own."""
_unblocks(dev::AbstractDevice) =
    _method(unblock!, typeof(dev)) !== _method(unblock!, AbstractDevice)

# Design: §11.8, §12.4, D-567.
# The run's end sets `last_take` under the same lock, so its last take finds what is
# reported here. `stopped` is read ahead of the report, so what a step takes is
# always logged. What none takes before the stop can be logged twice.
"""
Report a failure unless `last_take` is set, and add it to `to_log` where the run's end will
not log it.
"""
function _report_failure!(to_log, entry::RosterEntry, caught, last_take::Ref{Bool})
    control = entry.handle.control
    @lock control.wake begin
        stopped = @atomic control.stopped
        last_take[] || report!(entry, first(caught))
        stopped && !last_take[] || push!(to_log, caught)
    end
    nothing
end

# Design: §11.8, §12.4, D-567.
"""Log a failure, dropping a backend's throw, which must not end a run."""
function _log_failure(entry::RosterEntry, failure; details...)
    try
        @warn "$(nameof(typeof(failure))) from $(_who(entry)): $(message(failure))" details...
    catch err
        err isa InterruptException && rethrow()
    end
    nothing
end

# Design: §12.1, §12.4, D-570, D-571.
# `_finish!` sets `stopped` and clears a departure under the same lock, so none
# enters the word of a run that has ended. `_ended` turns an old task's away too.
"""Write the device's departure into an empty stop word unless its run is over."""
function _request_departure!(handle::DeviceHandle, how::Symbol)
    control = handle.control
    @lock control.wake _ended(handle) ||
        _request_stop!(control, DeviceDeparted(handle.writer.who, how))
    nothing
end

# Design: §11.6, §11.8, §12.2, §12.4, D-567, D-569, D-570, D-571.
# The log comes last, since a logging backend can hang. `last_take` turns true as
# the run takes the diagnostic cells for the last time (see `_report_failure!`).
"""
Run the entry's `loop`, report a crash as `DeviceCrash` instead of throwing,
and run `shutdown!` on every exit, then stop the run that requires the device.
"""
function _wrap(entry::RosterEntry, last_take::Ref{Bool})
    to_log = Tuple{DiagValue,Vector}[]
    how = :returned
    try
        invokelatest(loop, entry.dev, entry.handle)
    catch err
        if err isa InterruptException
            # The operator's stop, forwarded and never a crash (§11.6, D-132).
            _request_stop!(entry.handle.control, ControlRequestedStop(:interrupt))
        else
            how = :crashed
            # A throw an override of `unblock!` provoked is shutdown (§12.4(3)).
            unblocked = _ended(entry.handle) && _unblocks(entry.dev)
            crash = (DeviceCrash(err, entry.required), catch_backtrace())
            unblocked || _report_failure!(to_log, entry, crash, last_take)
        end
    finally
        Base.sigatomic_begin()
        caught = _shutdown!(entry)
        caught === nothing || _report_failure!(to_log, entry, caught, last_take)
        entry.required && _request_departure!(entry.handle, how)
        foreach(to_log) do (failure, backtrace)
            _log_failure(entry, failure; exception = (failure.cause, backtrace))
        end
        Base.sigatomic_end()
    end
    nothing
end

# Design: §12.4.
# `last_seen` is refreshed before the spawn, so a run's first wait observes that
# run's boundaries.
"""Spawn one task per entry running `_wrap`, and return the tasks."""
function _spawn!(entries::Vector{RosterEntry}, last_take::Ref{Bool})
    for entry in entries
        entry.handle.last_seen = entry.handle.control.counter
    end
    [Threads.@spawn _wrap(entry, last_take) for entry in entries]
end
