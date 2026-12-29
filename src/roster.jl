# The roster and claims (§11.3), with the attach-point slice of the device
# contract (§11.6). It holds the roots, the declared sides, the conformance
# check, both claim sources and the harness writer. `attach!`, `detach!` and
# staging live in sim.jl, the handle and the spawn in devices.jl, the binding
# conventions in bindings.jl and the trace in trace.jl.

# Design: §11.3, §11.6.
"""
    AbstractDevice

The abstract type every [device](@ref g-device) subtypes.

A device is a user type, `MyDevice <: AbstractDevice`, added to a simulation
with [`attach!`](@ref). It defines [`loop`](@ref), the one mandatory function.
The hooks [`init!`](@ref), [`shutdown!`](@ref) and [`unblock!`](@ref) are
optional and do nothing by default. For each device that takes part,
[`run!`](@ref) makes these calls.

- `init!(dev)`, on the task that called `run!`, in attachment order and before
  any `loop` starts.
- `loop(dev, handle)`, on a task of the device's own.
- `unblock!(dev)`, on the task that called `run!`, as the run shuts down.
- `shutdown!(dev)`, on the device's own task, once its `loop` has returned or
  thrown.

A device whose `init!` throws gets a `shutdown!` at once, on the task that called
`run!`, and neither of the other two calls.

A device's identity is its instance, compared by `===`. One object may hold at
most one [roster](@ref g-roster) entry, and two joysticks of one type are two
devices. Two immutable instances whose fields are themselves `===` count as one
device.

The device is attached under a [binding](@ref g-binding), which stays an
`attach!` argument and is never a device field. See [`AbstractBinding`](@ref)
for what it declares.
"""
abstract type AbstractDevice end

# Design: §11.3, §11.6.
"""
    AbstractBinding

The abstract type every [binding](@ref g-binding) subtypes.

A binding says what a [device](@ref g-device) may write and what it reads, and is
passed to [`attach!`](@ref) beside the device. [`TableBinding`](@ref) is the
shipped one, for a device that writes. For any other, define a type,
`MyBinding <: AbstractBinding`.

The type declares the device's sides with two `Bool` traits, [`is_input`](@ref)
and [`is_output`](@ref), both `false` by default. Each declared side carries its
own methods.

- The input side: [`claims`](@ref) names the [faces](@ref g-face) the device may
  write, or [`is_greedy`](@ref) asks for every face still unclaimed. The loop's
  [`map_input`](@ref) turns a datum into writes. A binding of your own defines
  `map_input` for its type, for example to parse bytes.
- The output side: [`reads`](@ref) names what the device reads from each
  [snapshot](@ref g-snapshot). The loop's [`map_output`](@ref) turns the
  gathered values into the device's output.

`attach!` checks the traits against the methods. A binding that declares neither
side, a declared side without its `claims` or `reads`, or one of those under a
`false` trait is refused as `BindingContractMismatch`.
"""
abstract type AbstractBinding end

# Design: §11.3, §11.6.
"""
    is_input(b::AbstractBinding) -> Bool

Return whether the [binding](@ref g-binding) declares the input side, `false`
unless its type defines a method.

A binding with an input side defines `is_input(::MyBinding) = true`, and a
[`claims`](@ref) method naming the [faces](@ref g-face) it may write unless it
declares [`is_greedy`](@ref). Sides are declared, never inferred. A binding
whose type defines no `is_input` method has no input side, whatever else it
defines.

[`attach!`](@ref) refuses a binding that defines `claims` without declaring the
input side as `BindingContractMismatch`. See [`is_output`](@ref) for the output
side.
"""
is_input(::AbstractBinding) = false  # COV_EXCL_LINE

# Design: §11.6.
"""
    is_output(b::AbstractBinding) -> Bool

Return whether the [binding](@ref g-binding) declares the output side, `false`
unless its type defines a method.

A binding with an output side defines `is_output(::MyBinding) = true` and a
[`reads`](@ref) method naming what it reads from each
[snapshot](@ref g-snapshot). Sides are declared, never inferred. A binding whose
type defines no `is_output` method has no output side, whatever else it
defines.

[`attach!`](@ref) refuses a binding that defines `reads` without declaring the
output side as `BindingContractMismatch`. See [`is_input`](@ref) for the input
side.
"""
is_output(::AbstractBinding) = false  # COV_EXCL_LINE

# Design: §11.3, §11.6.
"""
    is_greedy(b::AbstractBinding) -> Bool

Return whether the [binding](@ref g-binding) [claims](@ref g-claim) every
[face](@ref g-face) still unclaimed at attach, `false` by default.

`is_greedy` selects where an input-side binding's claim comes from.
[`attach!`](@ref) computes a greedy binding's [claim](@ref g-greedy-claim) as
every [root input](@ref g-root-input) no [device](@ref g-device) already
attached has claimed. It computes the claim once and never recomputes it, so
attachment order decides it. A greedy device is best attached last. An empty
remainder is legal and warns `EmptyGreedyClaim`.

A greedy binding declares [`is_input`](@ref) and defines no [`claims`](@ref)
method. `attach!` refuses a greedy binding without the input side, or one that
also defines `claims`, as `BindingContractMismatch`.
"""
is_greedy(::AbstractBinding) = false  # COV_EXCL_LINE

# Design: §11.6.
"""
    claims(b::AbstractBinding) -> collection of strings or symbols

Return the [root-input](@ref g-root-input) [faces](@ref g-face) an input-side
[binding](@ref g-binding) may write, called once at attach.

A binding that declares [`is_input`](@ref) defines `claims` for its type,
returning the face names as strings or symbols. [`attach!`](@ref) calls it once
and stakes what it names as the [device](@ref g-device)'s [claim](@ref g-claim).
Duplicates collapse. An empty collection is a legal claim to write nothing.
`claims` never returns a value meaning "every remaining face". A binding
declares [`is_greedy`](@ref) for that.

A binding that declares the input side, is not greedy and defines no `claims`
method is refused at attach as `BindingContractMismatch`. A face that names no
root input is refused as `AttachUnknownFace`, and a face another device already
claims as `ClaimConflict`.
"""
claims(b::AbstractBinding) = _refuse_binding(typeof(b), :claims_missing,
    " declares `is_input` and defines no `claims` enumeration — the enumeration is the " *
    "interface (§11.6)")

# Design: §11.6, §14.4.
"""
    reads(b::AbstractBinding) -> NamedTuple

Return the [read set](@ref g-read-set) the [binding](@ref g-binding)'s output
side gathers from each [snapshot](@ref g-snapshot).

A binding that declares [`is_output`](@ref) defines `reads` for its type. Its
read set is a `NamedTuple` of labeled [selectors](@ref g-selector), such as
`(; speed = get_output("plant", :v))`. The labels key the `NamedTuple` that
[`gather`](@ref) returns and [`map_output`](@ref) receives. [`attach!`](@ref)
calls it once and resolves it against the build, so a binding that no longer
matches its model fails at attach rather than sending wrong values.

A binding that declares the output side and defines no `reads` method is
refused at attach as `BindingContractMismatch`, as is a value that is not a
`NamedTuple` of selectors. A selector whose path names no
[component](@ref g-component) is refused as `PathResolution`, and any other
selector that does not resolve as `ReadResolution`.

The keyword method, `reads(; selectors...)`, builds the read set a service such
as [`series`](@ref) takes.
"""
reads(b::AbstractBinding) = _refuse_binding(typeof(b), :reads_missing,
    " declares `is_output` and defines no `reads` enumeration — the enumeration is the " *
    "interface (§11.6)")

"""Throw the refusal whose text is the binding type's name, then `fault`."""
@noinline _refuse_binding(@nospecialize(binding_type::Type), reason::Symbol, fault::String,
                          @nospecialize(observed) = nothing) =
    refuse(BindingContractMismatch(binding = _typename(binding_type), reason = reason,
                                   observed = observed, text = _typename(binding_type) * fault))

# `which` prints on its error path, where it names the candidates of an ambiguous
# call, and a package's method of `print` would invalidate it (see `_as_type`).
"""The method `fn` runs on arguments of `types`."""
_method(@nospecialize(fn), types::Type...) = invokelatest(which, fn, Tuple{types...})::Method

# Design: §11.6.
"""Throw `BindingContractMismatch` where a binding's traits disagree with its methods."""
function check_binding(b::AbstractBinding)
    binding_type = typeof(b)
    input_side, output_side, greedy = is_input(b), is_output(b), is_greedy(b)
    claims_drifted = _method(claims, binding_type) !== _method(claims, AbstractBinding)
    reads_drifted = _method(reads, binding_type) !== _method(reads, AbstractBinding)
    greedy && !input_side && _refuse_binding(binding_type, :greedy_without_input,
        " declares `is_greedy` without `is_input` — greediness is a claim source within " *
        "the input side, and a source without its side is meaningless (§11.6)")
    input_side || output_side || _refuse_binding(binding_type, :neither_side,
        " declares neither `is_input` nor `is_output` — a binding that touches nothing " *
        "is a configuration mistake, not a degenerate (§11.6)")
    input_side && greedy && claims_drifted && _refuse_binding(binding_type, :greedy_with_claims,
        " declares `is_greedy` and defines its own `claims` — the two claim sources are " *
        "alternatives, not layers (§11.6)")
    input_side || !claims_drifted || _refuse_binding(binding_type, :claims_without_input,
        " defines `claims` while `is_input` reads false — a method written and never " *
        "reached is exactly the drift this check catches (§11.6)")
    output_side || !reads_drifted || _refuse_binding(binding_type, :reads_without_output,
        " defines `reads` while `is_output` reads false — a method written and never " *
        "reached is exactly the drift this check catches (§11.6)")
    nothing
end

# Design: §11.6, Appendix C.
"""Throw `DeviceContractMismatch` where a device's type has no `loop` method of its own."""
function check_device(dev::AbstractDevice, b::AbstractBinding)
    device_type = typeof(dev)
    # against the handle type the wrapper calls with, which carries the binding's
    # type: a `loop(::device_type, ::DeviceHandle)` is a method, one narrowed on
    # the binding is too, and `Tuple{device_type,Any}` would see neither
    handle_type = DeviceHandle{typeof(b)}
    _method(loop, device_type, handle_type) ===
        _method(loop, AbstractDevice, handle_type) &&
        _refuse_device(_typename(device_type), :no_loop,
            " defines no `loop` method for its handle — the task body is the " *
            "authoring contract's one mandatory function, and a `loop` may narrow its " *
            "handle on the binding's type alone (§11.6, D-538)")
    nothing
end

"""Throw the refusal whose text is `device`, its type or its roster id, then `fault`."""
@noinline _refuse_device(device::String, reason::Symbol, fault::String) =
    refuse(DeviceContractMismatch(device = device, reason = reason, text = device * fault))

# Design: §11.3, §11.6, §12.4, D-261.
# `id` is monotonic per `Simulation` and never reused. The binding and the writer
# are the handle's, read through it.
"""One attached device, as the roster holds it."""
struct RosterEntry
    dev::AbstractDevice
    id::Int
    required::Bool                  # the per-attachment failure policy (§11.6, §12.4)
    handle::Any                     # the DeviceHandle; `Any` for include order only
end

# The assert names the handle's family, not a concrete type, so a field read
# behind it is a runtime lookup. It allocates nothing.
_handle(entry::RosterEntry) = entry.handle::DeviceHandle

_who(entry::RosterEntry) = _handle(entry).writer.who

# Design: §11.2, §11.3, §11.5, §11.8, §12.2, §12.4, D-193, D-200, D-256, D-260,
# D-261, D-537, D-540.
# The trace stays off the plane, and so does the table but for the `ports` of
# its writers, each over the cell a root input holds (code_rules.md).
"""The data plane's mutable holder of the roster, the writers and the publication."""
mutable struct DataPlane{ST<:SignalTable}
    const claimedby::ClaimIndex             # face → incumbent: the exclusivity index, with the roster's lock
    const abandoned::Vector{Tuple{AbstractDevice,Task}}   # tasks past their join, kept past a `detach!`
    const published::Published{ST}          # §11.2's `@atomic latest` holder
    const pool::Vector{Snapshot{ST}}        # the snapshots the loop publishes into, never shrunk
    const sim_hazard::HazardSlot{ST}        # `latest(sim)`'s slot, also in `hazards`
    const hazards::Vector{HazardSlot{ST}}   # every slot the loop scans; grown by attach! alone
    const inspection::ReentrantLock         # `latest(sim)`'s, which the loop never takes
    roster::Vector{RosterEntry}     # attachment order (§11.3)
    writers::Vector{Writer}         # the devices' in attachment order, the harness writer, the loop's
    next_id::Int
    next_pooled::Int                        # the pooled snapshot the next publication writes; 0 before a door
    inspected::Union{Nothing,Snapshot{ST}}  # the copy `latest(sim)` last returned
end

function DataPlane{ST}(executor::Executor) where {ST}
    writers = [Writer(executor, "harness", Symbol[f for (f, _) in executor.act.layout.root_inputs]),
               Writer(executor, "loop", Symbol[])]
    sim_hazard = HazardSlot{ST}(nothing)
    DataPlane{ST}(ClaimIndex(), Tuple{AbstractDevice,Task}[], Published{ST}(nothing), Snapshot{ST}[],
                  sim_hazard, [sim_hazard], ReentrantLock(), RosterEntry[], writers, 1, 0, nothing)
end

# Design: §11.6, §12.4, D-571.
"""The task of an earlier run that still holds `dev`, or `nothing`."""
function _old_task(plane::DataPlane, dev::AbstractDevice)
    slot = findfirst(((held, task),) -> held === dev && !istaskdone(task), plane.abandoned)
    slot === nothing ? nothing : last(plane.abandoned[slot])
end

_harness_writer(plane::DataPlane) = plane.writers[end-1]
_loop_writer(plane::DataPlane) = plane.writers[end]

# Design: §11.2, D-540.
# The loop's half of `_hold!`'s order: the store of `latest`, then the scan.
"""Publish `snapshot` as `latest`, then point `plane.next_pooled` at a pooled snapshot nothing names."""
function _install!(plane::DataPlane{ST}, snapshot::Snapshot{ST}) where {ST}
    @atomic :sequentially_consistent plane.published.latest = snapshot
    for (i, candidate) in enumerate(plane.pool)
        candidate === snapshot || _is_held(plane.hazards, candidate) || return (plane.next_pooled = i; nothing)
    end
    push!(plane.pool, copy(snapshot))     # a detached handle's take holds one more
    plane.next_pooled = length(plane.pool)
    nothing
end

function _is_held(hazards::Vector{HazardSlot{ST}}, snapshot::Snapshot{ST}) where {ST}
    for hazard in hazards
        (@atomic :sequentially_consistent hazard.held) === snapshot && return true
    end
    false
end

# Design: §11.2, §12.6, D-540.
# A snapshot of the wrong shape is replaced, never resized, since `latest` or a
# hazard slot may name it while a reader copies it.
"""
Grow the pool to one snapshot per rostered device and three more, each with a
status record per writer, and point `plane.next_pooled` at a free one.
"""
function _fill_pool!(plane::DataPlane{ST}, table::ST, build::Build) where {ST}
    n_writers = length(plane.writers)
    for (i, snapshot) in enumerate(plane.pool)
        length(snapshot.status.writers) == n_writers ||
            (plane.pool[i] = _blank_snapshot(table, build, n_writers))
    end
    while length(plane.pool) < length(plane.roster) + 3
        push!(plane.pool, _blank_snapshot(table, build, n_writers))
    end
    plane.next_pooled == 0 && (plane.next_pooled = 1)
    nothing
end

"""A snapshot holding no publication, its status `n_writers` blank records."""
_blank_snapshot(table::SignalTable, build::Build, n_writers::Int) =
    Snapshot(NaN, 0, 0, capture_table(table), build,
             FrameworkStatus(fill(WriterStatus("", EMPTY_RECENT, NO_COUNTS, NO_COUNTS, nothing, nothing),
                                  n_writers),
                             PacerStatus(nothing)))

# Design: §11.3.
"""Return the faces `b` claims, greedy or enumerated, throwing at an unknown face."""
function _claim(plane::DataPlane, layout::Layout, b::AbstractBinding, device::String)
    face_set = Symbol[f for (f, _) in layout.root_inputs]
    is_greedy(b) && return Symbol[f for f in face_set if !haskey(plane.claimedby.incumbents, f)]
    claim = Symbol[]
    for claimed in claims(b)
        face = Symbol(claimed)
        face in face_set || refuse(AttachUnknownFace(device = device, binding = _typename(b),
                                                     face = face, candidates = face_set))
        face in claim || push!(claim, face)
    end
    claim
end

# Design: §11.3, §11.4, D-261, D-498, D-525, D-536.
# Everything is derived before the first write, so a throw leaves the old roster
# whole. The harness writer's `stage!` takes the lock too, so a concurrent stage
# lands wholly in the old cell or the new.
"""
Install `roster` with the exclusivity index and the harness writer it implies,
dropping the batch pending in the old writer's cell.
"""
function reclaim!(plane::DataPlane, executor::Executor, roster::Vector{RosterEntry})
    incumbents = Dict{Symbol,String}(face => _who(entry) for entry in roster
                                     for face in _handle(entry).writer.faces)
    surface = Symbol[f for (f, _) in executor.act.layout.root_inputs if !haskey(incumbents, f)]
    # its diagnostic cell stays, with what it reported while stopped
    harness = Writer(executor, "harness", surface, _harness_writer(plane).diag)
    writers = Writer[[_handle(entry).writer for entry in roster]; harness; _loop_writer(plane)]
    index = plane.claimedby
    @lock index.lock begin
        plane.roster = roster
        index.incumbents = incumbents
        plane.writers = writers
    end
    nothing
end

# Design: §11.3, §11.4, §11.8.
# The tags are the published writer names, so a trace and a status agree.
"""
Each writer's `tag => faces` schema in the drain's order, the loop's left out, since it
stages nothing.
"""
_writer_schemas(plane::DataPlane) =
    Pair{String,Vector{Symbol}}[writer.who => copy(writer.faces) for writer in plane.writers[1:end-1]]
