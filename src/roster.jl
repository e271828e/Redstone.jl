# The roster and claims (§11.3), with the attach-point slice of the device
# contract (§11.6). It holds the roots, the declared sides, the conformance
# check, both claim sources and the harness writer. `attach!`, `detach!` and
# staging live in sim.jl, the handle and the spawn in devices.jl, the binding
# conventions in bindings.jl and the trace in trace.jl.

# Design: §11.3, §11.6.
"""
    AbstractDevice

The abstract type every [device](@ref g-device) subtypes, the root of the device
authoring contract.

A device is a user type, `MyDevice <: AbstractDevice`, added to a simulation
with [`attach!`](@ref). It defines [`loop`](@ref), the one mandatory function,
and optionally the hooks [`init!`](@ref), [`shutdown!`](@ref) and
[`unblock!`](@ref).

A device's identity is its instance, compared by `===`. One object may hold at
most one [roster](@ref g-roster) entry. Two instances of one type, such as two
joysticks, are two devices. Two immutable instances whose fields are themselves
`===` are `===`, so they count as one device.

The device is attached under a [binding](@ref g-binding), which stays an
`attach!` argument and is never a device field. See [`AbstractBinding`](@ref)
for what it declares.
"""
abstract type AbstractDevice end

# Design: §11.3, §11.6.
"""
    AbstractBinding

The abstract type every [binding](@ref g-binding) subtypes.

A binding is a value of a user type, `MyBinding <: AbstractBinding`, passed to
[`attach!`](@ref) beside the [device](@ref g-device). It declares the device's
sides with two `Bool` traits, [`is_input`](@ref) and [`is_output`](@ref), both
`false` by default. Each declared side carries its own methods.

- The input side: [`claims`](@ref) names the [faces](@ref g-face) the device may
  write, or [`is_greedy`](@ref) asks for every face still unclaimed. The loop's
  [`map_input`](@ref) turns a datum into writes. A binding of your own defines
  `map_input` for its type, for example to parse bytes.
- The output side: [`reads`](@ref) names what the device reads from each
  [snapshot](@ref g-snapshot). The loop's [`map_output`](@ref) turns the
  gathered values into the device's output.

The binding stays an `attach!` argument, never a device field. The same device
therefore binds differently per deployment, and narrowing the binding narrows
the [claim](@ref g-claim). [`TableBinding`](@ref) is the shipped data-driven
binding.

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
claims(b::AbstractBinding) = throw(DiagnosticError(
    BindingContractMismatch(binding = _typename(b), reason = :claims_missing)))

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
reads(b::AbstractBinding) = throw(DiagnosticError(
    BindingContractMismatch(binding = _typename(b), reason = :reads_missing)))

# Design: §11.6.
"""Throw `BindingContractMismatch` where a binding's traits disagree with its methods."""
function check_binding(b::AbstractBinding)
    binding_type = typeof(b)
    input_side, output_side, greedy = is_input(b), is_output(b), is_greedy(b)
    claims_drifted = which(claims, Tuple{binding_type}) !== which(claims, Tuple{AbstractBinding})
    reads_drifted = which(reads, Tuple{binding_type}) !== which(reads, Tuple{AbstractBinding})
    greedy && !input_side && throw(DiagnosticError(
        BindingContractMismatch(binding = _typename(binding_type), reason = :greedy_without_input)))
    input_side || output_side || throw(DiagnosticError(
        BindingContractMismatch(binding = _typename(binding_type), reason = :neither_side)))
    input_side && greedy && claims_drifted && throw(DiagnosticError(
        BindingContractMismatch(binding = _typename(binding_type), reason = :greedy_with_claims)))
    input_side || !claims_drifted || throw(DiagnosticError(
        BindingContractMismatch(binding = _typename(binding_type), reason = :claims_without_input)))
    output_side || !reads_drifted || throw(DiagnosticError(
        BindingContractMismatch(binding = _typename(binding_type), reason = :reads_without_output)))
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
    which(loop, Tuple{device_type,handle_type}) ===
        which(loop, Tuple{AbstractDevice,handle_type}) &&
        throw(DiagnosticError(DeviceContractMismatch(
            device = _typename(device_type), reason = :no_loop)))
    nothing
end

# Design: §11.3, §11.6, §12.4, D-261.
# `id` is monotonic per `Simulation` and never reused. The binding, the writer
# and the diagnostic cell are the handle's, read through it.
"""One attached device, as the roster holds it."""
struct RosterEntry
    dev::AbstractDevice
    id::Int
    drain::Function                 # the compiled (cell, scatter) pair as a callable, see _drain_thunk
    should_abort::Bool              # the per-attachment failure policy (§11.6, §12.4)
    account::WriterAccount          # the loop's private account behind the cell (§11.8)
    handle::Any                     # the DeviceHandle; `Any` for include order only
end

# The assert names the handle's family, not a concrete type, so a field read
# behind it is a runtime lookup. It allocates nothing.
_handle(entry::RosterEntry) = entry.handle::DeviceHandle

# Design: §11.8.
# A fresh string per publication would allocate on the quiet frame.
_who(entry::RosterEntry) = _handle(entry).who

# Design: §11.4, §11.5, D-202, D-260.
# The dynamic call that builds a thunk captures `table`, `writer` and `trc`
# concretely, so a drain allocates nothing and its record branch folds. Only
# `_compile_drains!` compiles one.
_drain_thunk(table, writer::Writer, trc, writer_index::Int) =
    () -> _drain!(table, writer, trc, writer_index)

# Design: D-261.
_no_drain() = throw(InternalInvariant("drain thunk called before a door compiled it"))

# Design: §11.2, §11.3, §11.5, §11.8, §12.2, §12.4, D-193, D-200, D-256, D-260,
# D-261, D-537, D-540.
# Mutable and abstractly typed, since the harness writer's type changes at each
# roster change. `run_tasks` empties under `wake`'s lock, as the loop reads it
# when it publishes. The table and the trace stay off the plane (code_rules.md).
"""The data plane's mutable holder of the roster, the writers and their diagnostic cells."""
mutable struct DataPlane{ST<:SignalTable}
    roster::Vector{RosterEntry}     # attachment order (§11.3): the drain applies in it
    harness::Writer                 # the derived-surface writer, recompiled at roster changes
    harness_drain::Function         # its drain thunk, compiled at each door
    harness_diag::DiagCell          # the harness writer's diagnostic cell (§11.8)
    harness_account::WriterAccount  # and the account behind it
    loop_diag::DiagCell             # the loop's own diagnostic cell (§11.8)
    loop_account::WriterAccount     # and the account behind it
    published::Published{ST}        # §11.2's `@atomic latest` holder
    const pool::Vector{Snapshot{ST}}        # the snapshots the loop publishes into, never shrunk
    next_pooled::Int                        # the pooled snapshot the next publication writes; 0 before a door
    const sim_hazard::HazardSlot{ST}        # `latest(sim)`'s slot, also in `hazards`
    const hazards::Vector{HazardSlot{ST}}   # every slot the loop scans; grown by attach! alone
    const inspection::ReentrantLock         # `latest(sim)`'s, which the loop never takes
    inspected::Union{Nothing,Snapshot{ST}}  # the copy `latest(sim)` last returned
    run_tasks::Dict{Int,Task}       # the run's device tasks, by device id (§12.2, D-193)
    claimedby::ClaimIndex           # face → incumbent: the exclusivity index, with the roster's lock
    next_id::Int
end

function DataPlane{ST}(layout::Layout) where {ST}
    harness = Writer(layout, Symbol[f for (f, _) in layout.root_inputs])
    sim_hazard = HazardSlot{ST}(nothing)
    DataPlane{ST}(RosterEntry[], harness, _no_drain, DiagCell(EMPTY_DIAG),
                  WriterAccount(), DiagCell(EMPTY_DIAG), WriterAccount(), Published{ST}(nothing),
                  Snapshot{ST}[], 0, sim_hazard, [sim_hazard], ReentrantLock(), nothing,
                  Dict{Int,Task}(), ClaimIndex(), 1)
end

# Design: §11.2, D-540.
# The loop's half of `_hold!`'s order: the store of `latest`, then the scan.
"""Publish `snapshot` as `latest`, then point `plane.next_pooled` at a pooled snapshot nothing names."""
function _install!(plane::DataPlane{ST}, snapshot::Snapshot{ST}) where {ST}
    @atomic :sequentially_consistent plane.published.latest = snapshot
    for (i, candidate) in enumerate(plane.pool)
        candidate === snapshot || _named(plane.hazards, candidate) || return (plane.next_pooled = i; nothing)
    end
    push!(plane.pool, copy(snapshot))     # a detached handle's take holds one more
    plane.next_pooled = length(plane.pool)
    nothing
end

function _named(hazards::Vector{HazardSlot{ST}}, snapshot::Snapshot{ST}) where {ST}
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
status of `n_writers` records, and point `plane.next_pooled` at a free one.
"""
function _fill_pool!(plane::DataPlane{ST}, table::ST, build::Build, n_writers::Int) where {ST}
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
    Snapshot(NaN, 0, 0, 0, capture_table(table), build,
             FrameworkStatus(fill(WriterStatus("", EMPTY_RECENT, KindCounts(), KindCounts(), nothing, nothing),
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
        face in face_set || throw(DiagnosticError(
            AttachUnknownFace(device = device, binding = _typename(b), face = face,
                              candidates = face_set)))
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
function reclaim!(plane::DataPlane, layout::Layout, roster::Vector{RosterEntry})
    incumbents = Dict{Symbol,String}(face => _who(entry) for entry in roster
                                     for face in _handle(entry).writer.faces)
    harness = Writer(layout, Symbol[f for (f, _) in layout.root_inputs
                                    if !haskey(incumbents, f)])
    index = plane.claimedby
    @lock index.lock begin
        plane.roster = roster
        index.incumbents = incumbents
        plane.harness = harness
    end
    nothing
end

# Design: §11.3, §11.4, §11.8.
# The tags are the published writer names, so a trace and a status agree.
"""
Each writer's `tag => faces` schema in the drain's order, the rostered devices
in attachment order and then the harness.
"""
function _writer_schemas(plane)
    schemas = Pair{String,Vector{Symbol}}[_who(e) => copy(_handle(e).writer.faces)
                                          for e in plane.roster]
    push!(schemas, "harness" => copy(plane.harness.faces))
    schemas
end

# Design: §11.4, §11.5, D-255, D-260, D-261, D-524, D-544.
# The indices follow `_writer_schemas`' order, behind the `inherited_count`
# schemas of a replayed recording. The loop calls a thunk through an untyped
# field, so one left uncompiled here compiles inside the run's first frame.
"""Compile every writer's drain thunk for the run whose trace is `trc`."""
function _compile_drains!(plane, table, trc, inherited_count::Int)
    for (i, entry) in enumerate(plane.roster)
        thunk = _drain_thunk(table, _handle(entry).writer, trc, inherited_count + i)
        precompile(thunk, ())
        plane.roster[i] = RosterEntry(entry.dev, entry.id, thunk, entry.should_abort,
                                      entry.account, entry.handle)
    end
    plane.harness_drain =
        _drain_thunk(table, plane.harness, trc, inherited_count + length(plane.roster) + 1)
    precompile(plane.harness_drain, ())
    nothing
end
