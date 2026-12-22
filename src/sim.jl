# The simulation that drives a `Model{Float64}` (§9.1, §9.2, §12.6): its
# doors, its run bracket and frame loop, the roster, and the data plane's
# staging, drain and publication. The stepper seam (§10.2) and the phase-body
# accessor (§9.7) are model.jl's.

# Design: §11.6, §12.4, §13.4, §13.5, §13.6, Appendix B, Appendix C, D-203,
# D-268, D-316.
"""
    TerminationSource

The abstract type of the typed source that ended a run.

A [`TerminationRecord`](@ref), which [`termination`](@ref) returns, holds one
in its `source` field. Each source is a struct whose fields say how the run
ended, and there are four.

- [`EndTimeReached`](@ref): the run stood at or past its `t_end` at a
  [frame](@ref g-frame) top.
- [`ModelRequestedStop`](@ref): an honoured [stop request](@ref g-stop-request)
  ended the run, and the source names the requester.
- [`ControlRequestedStop`](@ref): the calling code, a [device](@ref g-device) or
  Ctrl-C stopped the run, and the source names the issuer.
- [`LoopError`](@ref): a failure inside the loop aborted the run, and the
  source holds the failure.

A caller tells them apart by type, as in
`termination(sim).source isa EndTimeReached`.
"""
abstract type TerminationSource end

# Design: §13.5, D-203.
"""
    EndTimeReached

The termination source of a run that stood at or past its `t_end` at a
[frame](@ref g-frame) top.

It carries no fields. The
[termination record](@ref g-termination-record)'s own `t` is the time reached,
and the bound is the record's `policy.t_end`. Read the record with
[`termination`](@ref).
"""
struct EndTimeReached <: TerminationSource end

# Design: §13.5, D-203, D-316.
"""
    ModelRequestedStop

The termination source of a run ended by an honoured
[stop request](@ref g-stop-request).

When several honoured requests hold at once, the source names the first in the
build's order of requesters. Read the record with [`termination`](@ref).

A source holds these fields.

- `path`: the path of the requester's [component](@ref g-component).
- `port`: the name of the requester's [port](@ref g-port).
- `reason`: the requester's reason.
"""
struct ModelRequestedStop <: TerminationSource
    path::String
    port::Symbol
    reason::String
end
ModelRequestedStop(requester::Requester) =
    ModelRequestedStop(requester.path, requester.port, requester.reason)

# Design: §12.1, §12.4, §13.5, D-203, D-268.
"""
    ControlRequestedStop

The termination source of a run stopped by the calling code, a
[device](@ref g-device) or Ctrl-C.

It carries the stop's `issuer`. The issuer is `:code` from `stop!(sim)`, the
requesting device's [roster](@ref g-roster) label from `stop!(handle)`, such as
`"device 1 (Pad)"`, or `:interrupt` for Ctrl-C. The first issuer wins, so an
earlier stop keeps its issuer. Read the record with [`termination`](@ref).
"""
struct ControlRequestedStop <: TerminationSource
    issuer::Union{Symbol,String}
end

# Design: §12.4, §13.4, §13.5, §13.6, Appendix B, D-203.
"""
    LoopError

The termination source of a run aborted by a failure inside the loop.

`LoopError` is the abnormal source. A run ends with it when the loop fails. A
throw inside a [frame](@ref g-frame), whatever it throws, leaves the simulation
`errored`, and the previous [snapshot](@ref g-snapshot) is the run's final one.
A fault outside the frame, such as [`frame!`](@ref)'s refusal of a frame past
the last the run may take, leaves it `stopped` at its last settled
[boundary](@ref g-boundary). A single Ctrl-C never lands inside a frame, so it ends the run as a
stop. The throw Julia forces after repeated Ctrl-C can cut a frame, and that
frame ends the run with a `LoopError` that wraps the `InterruptException`.

`exception` holds the failure as the loop caught it. From inside a frame it is a
wrapper whose `cause` is the raw error or the failed check's diagnostic, beside
the time and the place in the frame where it was thrown. From outside the frame
it is the raw exception.

By the time a caller can read the source, the [tail](@ref g-tail) has already
run. [`run!`](@ref) says how a failed run ends, and [`termination`](@ref) how
its record is read.
"""
struct LoopError <: TerminationSource
    exception::Any
end

# Design: §12.1, §13.5, D-255, D-260, D-261, D-316.
"""The clock bound and the ignored requester paths one advance declares."""
struct StopPolicy
    t_end::Float64            # Inf = no clock bound
    ignored::Vector{String}   # requester paths not honoured, in the order given
end

# Design: §9.4, §12.6, §13.5, Appendix B, D-201, D-203, D-233, D-255, D-260,
# D-317.
"""
    TerminationRecord

The record of how a run ended, with its final time, its
[stop policy](@ref g-stop-policy), its source and its residue.

[`termination`](@ref) returns it once the run has ended. The
[termination record](@ref g-termination-record) is written once, as the run
ends, and every call that opens a run starts it without one. A record holds
these fields.

- `t`: the [boundary](@ref g-boundary) time of the run's final
  [snapshot](@ref g-snapshot), as a `Float64`.
- `policy`: the stop policy of the advance that ended the run.
- `source`: the typed source that ended the run, such as
  [`EndTimeReached`](@ref) or [`ModelRequestedStop`](@ref) with its
  fields.
- `residue`: the diagnostics the writers reported after the final snapshot,
  collected as the run ended, logged and never published.
"""
struct TerminationRecord
    t::Float64
    policy::StopPolicy
    source::TerminationSource
    residue::Vector{ResidueRecord}
end

# Design: §11.5, §12.6, Appendix B, D-218, D-255, D-260, D-261, D-317, D-527,
# D-543.
"""
    Run

The state of one run, with its [log](@ref g-log), its [trace](@ref g-trace), its
outcome, its two counters and whether it opened.

A simulation's current run is `sim.run`, and [`closed`](@ref) takes it.
[`init!`](@ref), [`overlay!`](@ref), [`restore!`](@ref) and [`replay!`](@ref)
each replace it with a fresh one, and nothing else does. A simulation starts
with an empty run, so every read finds one.

A run is unopened until the call that built it completes, as its last write.
It is open from then until its termination record is written, and closed after.
A call that throws after replacing the run leaves it unopened, and
[`lifecycle`](@ref) reads `:built`.

The run's contents are read through the simulation. [`series`](@ref) and
[`status_series`](@ref) read the log. [`trace`](@ref) builds a [`Trace`](@ref)
from the trace. [`termination`](@ref) returns the record of how the run ended.
[`mode`](@ref) says whether a recording is attached. The two counters are the
[frame](@ref g-frame) index and the [boundary](@ref g-boundary) ordinal, which
[`checkpoint`](@ref) returns beside the model's state.
"""
mutable struct Run
    const log::RunLog                             # §11.2's retained boundaries
    const trace::Union{Nothing,RunTrace}          # §11.5's recording, `nothing` under the switch
    feed::Union{Nothing,ReplayFeed}               # the attached recording: the mode's one source
    termination::Union{Nothing,TerminationRecord}   # the tail's one write (§13.5)
    frame::Int                                    # the frame index, completed frames since `t₀`
    boundary::Int    # the published-boundary ordinal (§12.3, D-230); boundary zero = 0
    @atomic opened::Bool   # the door's last write, read by any task (D-527)
end

# Design: §12.6, §13.5, Appendix B.
"""
    closed(run::Run) -> Bool

Return `true` once the run has ended and its
[termination record](@ref g-termination-record) is written.

`sim.run` holds the current [`Run`](@ref). `closed(sim.run)` answers whether the
run itself is over, while [`lifecycle`](@ref) answers for the simulation. For
why it ended, see [`termination`](@ref).
"""
closed(run::Run) = run.termination !== nothing

# Design: §9.2, §11.2, §11.3, §12.1, §12.3, §12.4, §12.6, §14.3, D-255, D-256,
# D-260, D-317, D-532, D-534, D-537.
"""
    Simulation

The runtime that drives a `Model{Float64}`, exchanges data with its
[devices](@ref g-device) and records its current run.

A simulation holds four values, each a field.

- `model`: the [`Model`](@ref) it runs, with its deployment and its build.
- `data_plane`: the data plane, through which the loop and the devices exchange
  data.
- `control`: the [control plane](@ref g-control-plane).
- `run`: the current run, with its [log](@ref g-log), its [trace](@ref g-trace)
  and its outcome.

`data_plane` holds the [roster](@ref g-roster) and the paths that write the
model's inputs. It also holds the latest [snapshot](@ref g-snapshot).

[`pause!`](@ref), [`resume!`](@ref), [`pace!`](@ref), [`margin!`](@ref) and
[`stop!`](@ref) write `control` from any task.

Only [`init!`](@ref), [`overlay!`](@ref), [`restore!`](@ref) and
[`replay!`](@ref) replace `run`, each with a fresh one.

A simulation is not thread-safe. Calls on it must not overlap, whichever task
makes each. The exceptions are the calls made for a running simulation,
[`stage!`](@ref), [`stop!`](@ref), [`pause!`](@ref), [`resume!`](@ref),
[`pace!`](@ref), [`margin!`](@ref), [`latest`](@ref), [`lifecycle`](@ref) and
the simulation's `show`. A run spawned on one task may thus be stopped from
another, and read there once it has returned. Any other overlap can give wrong
values or a wrong state with no error.
"""
mutable struct Simulation{M<:Model{Float64},ST<:SignalTable}
    const model::M
    const data_plane::DataPlane{ST}
    const control::Control
    run::Run
    # The only method that builds a simulation, so each one claims its model
    # and reads the table's type off it. The other forms compose through it.
    function Simulation(model::M; join_timeout = 5.0) where {M<:Model{Float64}}
        # The claim's compare-and-swap follows the collection and precedes the
        # simulation's allocations, so a race lost there throws `:claimed` alone
        # (§9.2, D-318).
        diags = Diagnostic[]
        join_timeout isa Real && join_timeout > 0 ||
            push!(diags, ArgumentInvalid(call = :Simulation, reason = :range,
                                         argument = :join_timeout, value = join_timeout))
        (@atomic :acquire model.consistent) &&
            push!(diags, ArgumentInvalid(call = :Simulation, reason = :consistent,
                                         argument = :model))
        (@atomic :acquire model.claimed) &&
            push!(diags, ArgumentInvalid(call = :Simulation, reason = :claimed, argument = :model))
        isempty(diags) || throw(DiagnosticError(diags))
        (@atomicreplace model.claimed false => true).success ||
            throw(DiagnosticError(ArgumentInvalid(call = :Simulation, reason = :claimed,
                                                  argument = :model)))
        table = model.exec.table
        run = Run(RunLog(true, true, _whole_ranges(table.blocks), Symbol[], String[], 1, typemax(Int), table),
                  nothing, nothing, nothing, 0, 0, false)
        ST = typeof(table)
        new{M,ST}(model, DataPlane{ST}(model.exec.act.layout),
                  Control(Float64(join_timeout)), run)
    end
end

# Design: §9.1, §9.2, §9.4, §12.4, §12.6, §13.5, Appendix B, Appendix C, D-198,
# D-229, D-255, D-256, D-260, D-261, D-317, D-318, D-527.
"""
    Simulation(model::Model{Float64}; join_timeout = 5.0) -> Simulation
    Simulation(deployment::Deployment; join_timeout = 5.0,
               chunk_size = 16) -> Simulation
    Simulation(build::Build; Δt_frame, Δt_base = nothing, h_max = nothing,
               h_min = nothing, algorithm = RK4(), firing_budget = 4,
               localization_tol = 1e-6, localization_budget = 8,
               attempt_budget = 7, join_timeout = 5.0,
               chunk_size = 16) -> Simulation
    Simulation(root::AbstractComponent; Δt_frame, Δt_base = nothing,
               h_max = nothing, h_min = nothing, algorithm = RK4(),
               firing_budget = 4, localization_tol = 1e-6, localization_budget = 8,
               attempt_budget = 7, join_timeout = 5.0, chunk_size = 16) -> Simulation

Construct a simulation around a `Model{Float64}`, with no
[device](@ref g-device) attached and an empty run.

The simulation also owns a fresh [control plane](@ref g-control-plane). A
simulation claims its model once and never shares it.

A model at any other scalar type is a `MethodError` here. A model already
claimed by a simulation, or consistent, is refused as `ArgumentInvalid` before
anything is allocated. A consistent model's state would be lost at the first
call that opens a run, so such a state enters through [`restore!`](@ref).

The other three forms compose through a `Float64` model.
`Simulation(deployment; join_timeout, chunk_size)` is
`Simulation(Model(deployment; chunk_size); join_timeout)`.
`Simulation(build; kw...)` is
`Simulation(Deployment(build; grid keywords...); other keywords...)`, and
`Simulation(root; kw...)` calls [`build`](@ref) first.

The grid, algorithm and event keywords are [`Deployment`](@ref)'s, documented
and refused as `DeploymentInvalid` there, and `chunk_size` is [`Model`](@ref)'s.
[`Δt_frame`](@ref g-dt_frame) is required, as for [`Deployment`](@ref).

`join_timeout` is a positive real, refused as `ArgumentInvalid` otherwise. It
never changes the trajectory.

The [stop policy](@ref g-stop-policy) and the recording are not configured here.
`t_end` and `ignore_stop_requests` are keywords of each advance, [`run!`](@ref),
[`replay!`](@ref) and [`step!`](@ref). `trace`, `log_signals`, `log_status`,
`log_every` and `log_max`
are keywords of the calls that open a run, [`init!`](@ref), [`overlay!`](@ref),
[`restore!`](@ref) and [`replay!`](@ref).

# Keywords

- `join_timeout`: the limit, in seconds of wall clock, on joining the device
  tasks when a run shuts down.
"""
Simulation(::Model{Float64})

# Design: §9.2, D-254, D-317.
Simulation(deployment::Deployment; join_timeout = 5.0, chunk_size = 16) =
    Simulation(Model(deployment; chunk_size); join_timeout)
Simulation(build::Build; join_timeout = 5.0, chunk_size = 16, kw...) =
    Simulation(Deployment(build; kw...); join_timeout, chunk_size)
Simulation(root::AbstractComponent; kw...) = Simulation(build(root); kw...)

warnings(sim::Simulation) = warnings(sim.model)

# Design: §13.5, D-255, D-256.
# A finite bound is checked before the conversion, so one past the frame range
# is refused rather than rounded to `Inf`.
"""`t_end` as a `Float64`, or a thrown `ArgumentInvalid` that names `call`."""
_t_bound(sim::Simulation, t_end, call::Symbol) =
    (t_end isa Real && t_end ≥ 0 && _frames_fit(sim.model, t_end)) ? Float64(t_end) :
    throw(DiagnosticError(ArgumentInvalid(call = call, reason = :range,
                                          argument = :t_end, value = t_end)))

# Design: §12.1, D-269.
"""`p` as a `Float64`, or a thrown `ArgumentInvalid` that names `call`."""
_pace_value(p, call::Symbol) = (p isa Real && p > 0) ? Float64(p) :
    throw(DiagnosticError(ArgumentInvalid(call = call, reason = :range,
                                          argument = :pace, value = p)))
"""`value` as a `Float64`, or a thrown `ArgumentInvalid` that names `call`."""
_margin_value(value, call::Symbol) = (value isa Real && value ≥ 0) ? Float64(value) :
    throw(DiagnosticError(ArgumentInvalid(call = call, reason = :range,
                                          argument = :margin, value = value)))

_t_end_frame(sim::Simulation, t_end::Float64) = _frames_to(sim.model, t_end)

# Design: §12.7, §13.5, D-249, D-316.
"""
The ignored requesters' paths, each once and in order, with every unknown path
recorded in `diags`.
"""
function _ignored_requests(layout::Layout, ignore_stop_requests, diags::Vector{Diagnostic};
                           site::Symbol)
    candidates = unique!([requester.path for requester in layout.requesters])   # roster order
    ignored = String[]
    if ignore_stop_requests === :all
        append!(ignored, candidates)
    else
        for requested in ignore_stop_requests
            requester_path = string(requested)
            if !(requester_path in candidates)
                push!(diags, StopRequestInvalid(path = requester_path, site = site,
                                                candidates = candidates))
                continue
            end
            requester_path in ignored || push!(ignored, requester_path)
        end
    end
    ignored
end

"""The paths an advance ignores when it ignores none, one object never written."""
const NONE_IGNORED = String[]

# Design: §13.1, D-229.
# A symbol other than `:all` iterates nothing and a string iterates its
# characters, so the shape is refused before the path pass. The default skips
# the pass, whose vectors a script that steps one frame at a time pays each frame.
"""The collecting method's paths, or a thrown `DiagnosticError` of every refusal."""
function _ignored_requests(layout::Layout, ignore_stop_requests; site::Symbol)
    ignore_stop_requests === :all || !(ignore_stop_requests isa Union{Symbol,AbstractString}) ||
        throw(DiagnosticError(ArgumentInvalid(call = site, reason = :range,
                                              argument = :ignore_stop_requests,
                                              value = ignore_stop_requests)))
    ignore_stop_requests === () && return NONE_IGNORED
    diags = Diagnostic[]
    r = _ignored_requests(layout, ignore_stop_requests, diags; site)
    isempty(diags) || throw(DiagnosticError(diags))
    r
end

# Design: §13.5, D-255, D-260, D-261, D-316, D-547.
# The bound throws before the paths are read, so a call with a bad bound and a
# bad path is refused for the bound.
"""The advance's `StopPolicy`, or a thrown `DiagnosticError`."""
function _bind_policy(sim::Simulation, t_end, ignore_stop_requests, site::Symbol)
    bound = _t_bound(sim, t_end, site)
    StopPolicy(bound, _ignored_requests(sim.model.exec.act.layout, ignore_stop_requests; site))
end

# Design: §11.3, §12.6, §13.4, §13.6, Appendix B, D-223, D-317, D-527, D-541.
# Every writer stores the run's termination and the model's `consistent` before
# it clears the running flag, which this reads first. The safepoint lets a
# collection past a script that polls.
"""
    lifecycle(sim::Simulation) -> Symbol

Return the simulation's [lifecycle](@ref g-service-lifecycle) state, one of five
symbols.

Any task may read the state. The five states are these.

- `:built`: the [buffers](@ref g-buffer) are allocated and no run has opened.
  A throw inside [`init!`](@ref), [`overlay!`](@ref), [`restore!`](@ref) or
  [`replay!`](@ref) after its checks returns the simulation here, whether in
  [boundary zero](@ref g-boundary-zero), a settling, a copy or anywhere else.
- `:initialized`: consistent at a [boundary](@ref g-boundary) and ready to
  advance. [`init!`](@ref) establishes it, and a completed [`step!`](@ref)
  returns to it. A run is open, and its [roster](@ref g-roster) is fixed until
  it ends.
- `:running`: [`run!`](@ref), [`replay!`](@ref) or `step!` holds the loop.
- `:stopped`: the run has ended, and its
  [termination record](@ref g-termination-record) is written.
- `:errored`: a failure inside the loop left the model's state inconsistent.

`:stopped` and `:errored` are the two terminal states. [`mode`](@ref) reads the
[input mode](@ref g-input-mode) beside it.

A script may poll `lifecycle` while the simulation runs. Each call is a point
where Julia's garbage collector may run. Code between two calls that neither
allocates nor waits may delay every collection in the process by its length.
"""
function lifecycle(sim::Simulation)
    GC.safepoint()
    (@atomic :acquire sim.control.running) && return :running
    while true
        run = sim.run
        (@atomic :acquire run.opened) || return :built
        (@atomic :acquire sim.model.consistent) && return closed(run) ? :stopped : :initialized
        # A door installs its run before it clears the model. An opened run read
        # before the install, beside the cleared model, would read `errored`.
        sim.run === run && return :errored
    end
end

# Design: §12.6, §12.7, D-218, D-219, D-260.
"""
    mode(sim::Simulation) -> Symbol

Return the [input mode](@ref g-input-mode), `:live` or `:replay`.

Under `:live` the model's inputs come from the
[staging cells](@ref g-staging-cell), which [`stage!`](@ref) and the
[devices](@ref g-device) write. Under `:replay` they come from the recording
that [`replay!`](@ref) attached. The mode is independent of the
[`lifecycle`](@ref) state, which says whether the simulation may advance at all.

While the mode is `:replay`, the recording bounds every advance. No advance runs
past its last [frame](@ref g-frame), and the mode returns to `:live` when an
advance halts there.

Every call that opens a run sets the mode. [`init!`](@ref), [`overlay!`](@ref)
and [`restore!`](@ref) set `:live`, and `replay!` sets `:replay`, under
`restore = false` too. [`live!`](@ref) changes it alone, and only while the
simulation may advance. In a terminal state the mode does not matter, since
nothing advances. Only a `stopped` simulation advances again, once a call opens
a new run.
"""
mode(sim::Simulation) = sim.run.feed === nothing ? :live : :replay

# Design: §12.6, §13.5, D-203, D-255.
"""
    termination(sim::Simulation) -> TerminationRecord or nothing

Return the current run's [termination record](@ref g-termination-record), or
`nothing` while the run is open.

The termination record is a [`TerminationRecord`](@ref), and its `source` field
holds the [`TerminationSource`](@ref) that ended the run.

The record is written once, as the run ends, and `closed(sim.run)` turns `true`
with it. Each call that opens a run starts it without a record, so a record of
an earlier run is never returned.
"""
termination(sim::Simulation) = sim.run.termination

# Design: §13.5, D-203, D-233, D-255, D-260.
# The copy keeps `NONE_IGNORED` out of the user's hands.
"""The run's `TerminationRecord`, at the latest snapshot's `t`."""
_record(sim::Simulation, policy::StopPolicy, source::TerminationSource,
        residue::Vector{ResidueRecord}) =
    TerminationRecord(_published(sim).t, StopPolicy(policy.t_end, copy(policy.ignored)), source,
                      residue)

# Design: §13.5, D-261, D-316, D-547.
# The requester roster is index-aligned with the `StopFlag` block, which a model
# without requesters does not have.
"""The first honoured requester holding in the latest snapshot, or `nothing`."""
function _stop_hit(sim::Simulation, ignored::Vector{String})
    requesters = sim.model.exec.act.layout.requesters
    isempty(requesters) && return nothing
    snapshot = _published(sim)
    flags = getfield(snapshot.table.blocks, STOP_FLAG_KEY)
    for (i, requester) in enumerate(requesters)
        flags[i] === STOP_REQUESTED && !(requester.path in ignored) && return requester
    end
    nothing
end

# Design: §12.6, D-219.
function _assert_advanceable(sim::Simulation, op::Symbol)
    lifecycle_state = lifecycle(sim)
    lifecycle_state === :initialized && return nothing
    lifecycle_state === :built && throw(DiagnosticError(
        MissingInit(op = op, status = lifecycle_state)))
    lifecycle_state === :running && throw(DiagnosticError(
        ServiceLifecycle(op = op, status = :running, legal = collect(ADVANCE_LEGAL))))
    lifecycle_state === :stopped && throw(DiagnosticError(
        ServiceLifecycle(op = op, status = :stopped, legal = collect(ADVANCE_LEGAL))))
    throw(DiagnosticError(ServiceLifecycle(op = op, status = :errored, legal = collect(ADVANCE_LEGAL))))
end

# Design: §11.3, §12.6, §13.6, D-232, D-317.
"""Throw `ServiceLifecycle` while `sim` is `:running`."""
assert_stopped(sim::Simulation, op::Symbol) =
    lifecycle(sim) === :running ?
    throw(DiagnosticError(ServiceLifecycle(op = op, status = :running,
                                           legal = collect(READER_LEGAL)))) : nothing

# Design: §11.3, §12.6, D-232, D-522.
"""Throw `ServiceLifecycle` unless `sim` is `:built` or `:stopped`, where no run is open."""
function assert_configurable(sim::Simulation, op::Symbol)
    lifecycle_state = lifecycle(sim)
    lifecycle_state in ROSTER_LEGAL || throw(DiagnosticError(ServiceLifecycle(
        op = op, status = lifecycle_state, legal = collect(ROSTER_LEGAL))))
    nothing
end

# The model's doors on the simulation, each forwarded to its model (model.jl, D-317).
phase_bodies(sim::Simulation) = phase_bodies(sim.model)
# `apply!` takes the model's ungated `_apply_plan!`, since the simulation
# holds the claim that the model's gate checks (D-318).
apply!(sim::Simulation, plan::ConditionPlan) = _apply_plan!(sim.model, plan)
@inline evaluate!(sim::Simulation) = evaluate!(sim.model)
@inline boundary!(sim::Simulation, tick::Int) = boundary!(sim.model, tick)
@inline offtick_boundary!(sim::Simulation) = offtick_boundary!(sim.model)
@inline boundary_zero!(sim::Simulation) = boundary_zero!(sim.model)
@inline integrate!(sim::Simulation, h) = integrate!(sim.model, h)

# Design: §11.4, §11.8, §12.6, D-255, D-274.
# The log, the trace, the feed and the record need no clearing, since each door
# has installed a fresh `Run` before this call. A stage in flight is waited out,
# so every cell is left empty.
function _reset_periphery!(sim::Simulation)
    _reset_accounts!(sim, sim.data_plane.roster)
    for entry in sim.data_plane.roster
        _empty_cell!(_handle(entry).writer.cell)
    end
    _empty_cell!(sim.data_plane.harness.cell)
    @atomic sim.control.stop_issuer = nothing
    nothing
end

_empty_cell!(@nospecialize(cell::StagingCell)) =
    (_wait_pending!(cell) && _leave!(cell, CELL_EMPTY); nothing)

# Design: §9.1, §11.2, D-229, D-261.
# Each door calls it after its lifecycle gate and before its first write. Neither
# it nor `_reserve_log` compiles for a read set's type, so a new selection costs little.
"""
Throw one `DiagnosticError` of every recording keyword or `restore` out of range and every
unresolved read of a `log_signals` read set, else return the kept ranges and the set's labels.
"""
Base.@nospecializeinfer function _check_recording(sim::Simulation, call::Symbol, trace_switch,
                                                  @nospecialize(log_signals), log_status,
                                                  log_every, log_max, restore = true)
    diags = Diagnostic[]
    _arg(argument, v) = push!(diags, ArgumentInvalid(call = call, reason = :range,
                                                     argument = argument, value = v))
    trace_switch isa Bool || _arg(:trace, trace_switch)
    blocks = sim.model.exec.table.blocks
    ranges, labels = _whole_ranges(blocks), Symbol[]
    if log_signals isa Reads
        reader, refusals = _resolve_reads(log_signals, sim.model.deployment.build, Float64;
                                          source = :table)
        append!(diags, refusals)
        isempty(refusals) &&
            (ranges = _selected_ranges(sim.model.exec.act.layout, blocks, reader.entries))
        labels = log_signals.labels
    else
        log_signals isa Bool || _arg(:log_signals, log_signals)
    end
    log_status isa Bool || _arg(:log_status, log_status)
    log_every isa Integer && 1 ≤ log_every ≤ typemax(Int) || _arg(:log_every, log_every)
    (log_max isa Integer && 1 ≤ log_max ≤ typemax(Int)) || log_max === Inf ||
        _arg(:log_max, log_max)
    restore isa Bool || _arg(:restore, restore)
    isempty(diags) || throw(DiagnosticError(diags))
    (ranges, labels)
end

# Design: §11.2.
"""Per leaf eltype, the whole block as one range."""
_whole_ranges(blocks::NamedTuple{K}) where {K} =
    NamedTuple{K}(Tuple(UnitRange{Int}[1:length(block)] for block in blocks))

# Design: §11.2, §14.4.
# A read names a leaf. The log keeps the whole cell the leaf lies in.
"""Per leaf eltype, the sorted disjoint ranges of the cells a selection's `entries` read."""
function _selected_ranges(layout::Layout, blocks::NamedTuple{K}, entries::Vector{Any}) where {K}
    cell_at = Dict{Tuple{Symbol,Int},Any}()   # (eltype key, leaf position) => the cell holding it
    for addr in values(layout.addr)
        P = typeof(addr).parameters[1]
        for (k, L) in enumerate(leaf_eltypes(P)), j in 1:count(==(L), leaf_types(P))
            cell_at[(_cell_key(L), addr.offsets[k] + j)] = addr
        end
    end
    wanted = Dict{Symbol,Vector{UnitRange{Int}}}(key => UnitRange{Int}[] for key in K)
    for entry in entries
        leaf = entry.addr
        leaf_type = typeof(leaf).parameters[1]
        cell = cell_at[(_cell_key(first(leaf_eltypes(leaf_type))), leaf.offsets[1] + 1)]
        P = typeof(cell).parameters[1]
        for (k, L) in enumerate(leaf_eltypes(P))
            push!(wanted[_cell_key(L)], cell.offsets[k] .+ (1:count(==(L), leaf_types(P))))
        end
    end
    NamedTuple{K}(Tuple(_merged(wanted[key]) for key in K))
end

function _merged(ranges::Vector{UnitRange{Int}})
    merged = UnitRange{Int}[]
    for range in sort!(ranges; by = first)
        if !isempty(merged) && first(range) ≤ last(merged[end]) + 1
            merged[end] = first(merged[end]):max(last(merged[end]), last(range))
        else
            push!(merged, range)
        end
    end
    merged
end

# Its own frame, so no root keeps a refused log through `_reserve_log`'s collection.
@noinline function _mapped_log(table::SignalTable, log_parameters...)
    run_log = RunLog(log_parameters..., table)
    (run_log.signals || run_log.status) && _add_page!(run_log, table)
    run_log
end

# Design: §9.8, §11.2, D-137, D-530.
# After the checks and before the first write, so a refusal leaves the old run
# installed with its log (see `_open_run!`).
"""
Reserve the log of the run a door opens, or throw `ArgumentInvalid` with the
reason `:reservation` when the system refuses it.
"""
Base.@nospecializeinfer function _reserve_log(sim::Simulation, call::Symbol, recording,
                                              @nospecialize(log_signals), log_status::Bool,
                                              log_every, log_max)
    ranges, labels = recording
    writer_names = String[[_who(entry) for entry in sim.data_plane.roster]; "harness"; "loop"]
    bound = log_max === Inf ? typemax(Int) : Int(log_max)
    try
        _mapped_log(sim.model.exec.table, log_signals !== false, log_status, ranges, labels,
                    writer_names, Int(log_every), bound)
    catch err
        err isa SystemError || err isa OverflowError || err isa OutOfMemoryError || rethrow()
        err isa OverflowError || GC.gc()         # frees what the refused log had mapped
        throw(DiagnosticError(ArgumentInvalid(call = call, reason = :reservation,
                                              argument = :log_max, value = log_max)))
    end
end

# Design: §9.8, §11.5, §12.6, D-543.
# After `_reserve_log`, so a log the system refuses leaves no page mapped for
# its collection to miss. A refused page maps nothing.
"""
Reserve the trace of the run a door opens, `nothing` under `trace = false`, or throw
`ArgumentInvalid` with the reason `:reservation` when the system refuses its first page.
"""
function _reserve_trace(sim::Simulation, call::Symbol,
                        inherited::Vector{Pair{String,Vector{Symbol}}}, trace_switch::Bool)
    trace_switch || return nothing
    try
        RunTrace(sim.model.exec.act.layout, vcat(inherited, _writer_schemas(sim.data_plane)))
    catch err
        err isa SystemError || err isa OutOfMemoryError || rethrow()
        throw(DiagnosticError(ArgumentInvalid(call = call, reason = :reservation,
                                              argument = :trace, value = trace_switch)))
    end
end

# Design: §9.8, §11.2.
# The collector does not count mapped memory, so only a collection finds a log
# nothing holds. The mark is what the last one here left, or the lowest count since.
# `total` is an argument so a test can drive the check (see `_report_log_memory!`).
"""
Run a full collection when the logs have mapped a sixteenth of `total` past the
mark, set the mark, and return whether it ran.
"""
function _collect_dropped_logs(total::Integer)
    LOG_MAPPED[] - LOG_KEPT[] ≥ Int(total) ÷ 16 || return false
    LOG_KEPT[] = LOG_MAPPED[]     # first, since the finalizers the collection runs lower it
    GC.gc()
    true
end

# Design: §9.8, §11.2, D-027.
# `total` is an argument so a test can drive the check below the machine's memory.
function _report_log_memory!(plane::DataPlane, run_log::RunLog, total::Integer)
    reserved = _reservation_bytes(run_log)
    reserved > total ÷ 2 && report_cell!(plane.loop_diag, LogMemory(reserved, Int(total)))
    nothing
end

# Design: §11.2, §11.5, §12.6, §12.7, D-255, D-260, D-261, D-274, D-317, D-524,
# D-527, D-540, D-543, D-544.
# The trace's length starts at `frame`, so its records carry the trajectory's
# own frame ordinals. A door calls it first among its writes, so a throw past it
# leaves an unopened run. Only the collector unmaps the replaced log.
"""
Install the run a door opens, with `run_log` its log, `run_trace` its trace, `header` its
checkpoint or `nothing` where the door takes it later and `inherited` a recording's schemas.
"""
function _open_run!(sim::Simulation, run_log::RunLog, run_trace::Union{Nothing,RunTrace},
                    header, inherited, feed, frame::Int, boundary::Int)
    run_trace === nothing || (run_trace.header = header; run_trace.frames = frame)
    sim.run = Run(run_log, run_trace, feed, nothing, frame, boundary, false)
    _fill_pool!(sim.data_plane, sim.model.exec.table, sim.model.deployment.build,
                length(sim.data_plane.roster) + 2)
    _collect_dropped_logs(Sys.total_memory())
    _take!(sim.data_plane.loop_diag)              # a replaced log's advisory, which no frame drained
    _report_log_memory!(sim.data_plane, run_log, Sys.total_memory())
    _compile_drains!(sim.data_plane, sim.model.exec.table, run_trace, length(inherited))
    feed === nothing || _precompile_feed(feed, sim.data_plane, run_trace)
    nothing
end

# Design: §6.3, §10.5, §10.6, §11.2, §11.4, §11.5, §11.8, §12.6, §12.7, §13.4,
# §13.5, §13.6, §14.1, §14.3, §14.5, §14.6, Appendix B, D-029, D-038, D-063,
# D-205, D-218, D-223, D-255, D-260, D-261, D-274, D-317, D-457, D-527, D-543.
"""
    init!(sim::Simulation, condition = set(); t0 = 0, trace = true,
          log_signals = true, log_status = true, log_every = 1,
          log_max = 65536) -> Nothing

Initialize the simulation from a [condition](@ref g-condition) on the declared
defaults, and run [boundary zero](@ref g-boundary-zero) at `t0`.

`init!` resets the state to the declared defaults, applies the condition's
overrides, sets the clock to `t0` and runs boundary zero. The condition is
addressed by [component](@ref g-component) path and built with [`set`](@ref) and
its combinators. [Root inputs](@ref g-root-input) have no declared default, so
the condition must give every one of them a value.

Boundary zero derives every output's value from the state. Every
[event](@ref g-state-event) starts as not [holding](@ref g-edge-semantics), so
an event that already holds in the initialized state fires at `t0`. Calling
`init!` again resets the state and the events from scratch, and such an event
fires again at the new `t0`.

`init!` opens a fresh run, with a new [log](@ref g-log) and a new
[trace](@ref g-trace) rather than cleared ones, and the
[input mode](@ref g-input-mode) back at `:live`. It clears the
[stop word](@ref g-stop-word). The [trace header](@ref g-trace-header) is the
[checkpoint](@ref g-checkpoint) taken after boundary zero publishes, and
[`replay!`](@ref) restores it rather than running boundary zero again.

`init!` also drops every [batch](@ref g-batch) still waiting, so nothing staged
earlier reaches the new trajectory. Stage after `init!` and before
[`run!`](@ref), and the batch waits for the first [frame](@ref g-frame).

The [diagnostic cells](@ref g-diagnostic-cell) are not cleared. A rejection
recorded while stopped therefore still reaches the
[status](@ref g-framework-status) of the [snapshot](@ref g-snapshot) of the next
run's first frame.

`init!` is the only call that runs boundary zero, and a completed boundary zero
is what [`run!`](@ref) and [`step!`](@ref) need. [`restore!`](@ref) and
[`replay!`](@ref) are the alternatives, which start from a checkpoint in the
condition's place. To start again from a saved state, call
[`checkpoint`](@ref), then `restore!`, then `run!`.

Time is a keyword, never a condition [entry](@ref g-entry).

Turn `trace` off only to save memory in a long session, since an untraced
session can never be reproduced. The trace keeps its batches in pages, the first
reserved here and the others as it fills. A page the system refuses ends the
run `errored`, and [`trace`](@ref) still returns what the run recorded.

The [log](@ref g-log) keeps the run's first and latest
[boundaries](@ref g-boundary), and at `log_max` it thins its middle by doubling
its stride. It copies each boundary it keeps into storage it reserves here: up
to `log_max + 2` boundaries under a finite bound, reserved whole, and under
`log_max = Inf` a first page, with others added as it fills. Memory is committed
as a boundary is first written. [`series`](@ref) reads the signals it logged and
[`status_series`](@ref) the framework status. Under `log_max = Inf`, a page the
system refuses ends the run `errored`, and both still read what the log holds.
A finite bound reserves all its storage here, so it cannot fail this way.

The five recording keywords never change the trajectory. Two runs that differ
only in them produce bitwise-identical trajectories. Each configures the run
this call opens, and the next run follows whatever its own call declares.
[`overlay!`](@ref), [`restore!`](@ref) and [`replay!`](@ref) take the same five.

`init!` is refused as `ServiceLifecycle` while the simulation is `running`, and
once it is `errored`. A recording keyword out of range is refused as
`ArgumentInvalid`, and so is a log's storage or a trace's first page that the
system refuses to reserve, with the reason `:reservation`. A `log_signals` read
that does not resolve is refused as `PathResolution` or `ReadResolution`. A condition that does not
resolve against the build is refused as
`ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`, and a root input the condition leaves without a value as
`UninitializedInputs`. Every refusal comes before any write, so a refused
`init!` leaves the simulation exactly as it was. The reservations of the log
and of the trace's first page come last, and one the system refuses or an
interrupt cuts leaves the old run and its log as they were too.

A throw inside boundary zero, an `InterruptException` included, arrives as a
`StepError` with `boundary` 0 and host `:boundary_zero`. It leaves the
simulation `built`, with no trace, and `init!`, `restore!` and `replay!` legal
again. `init!` under the same condition reproduces it, unless an interrupt cut
it. Any other throw after the refusals, an interrupt included, also leaves the
simulation `built`. The last run's log is gone by then, and [`series`](@ref) and
[`status_series`](@ref) read the new one, empty unless boundary zero published.

# Keywords

- `t0`: the start time, held exact: a `Rational{Int}` or an integer, or a float
  at its exact value, so `-3//10` is the decimal and `-0.3` the float nearest
  it. Refused as `ArgumentInvalid` if not finite, if `Rational{Int}` cannot hold
  it exactly, as for `1e-4`, or if the run from it could take no frame.
- `trace`: record the input trace of this run.
- `log_signals`: the signals the log keeps, `true` for every
  [cell](@ref g-signal-table), `false` for none, or a [read set](@ref g-read-set)
  from [`reads`](@ref), whose entries' whole cells it keeps.
- `log_status`: keep the [framework status](@ref g-framework-status) of each
  logged boundary.
- `log_every`: keep every `log_every`-th published [boundary](@ref g-boundary)
  in the log, an integer of at least 1.
- `log_max`: the most boundaries the log keeps between its first and latest, an
  integer of at least 1, or `Inf` for no bound. An odd bound keeps one fewer.
"""
function init!(sim::Simulation, condition = set(); t0 = 0, trace = true,
               @nospecialize(log_signals = true), log_status = true, log_every = 1, log_max = 65536)
    lifecycle_state = lifecycle(sim)
    lifecycle_state === :running && throw(DiagnosticError(
        ServiceLifecycle(op = :init!, status = :running, legal = collect(STOPPED_SIM_LEGAL))))
    lifecycle_state === :errored && throw(DiagnosticError(
        ServiceLifecycle(op = :init!, status = :errored, legal = collect(STOPPED_SIM_LEGAL))))
    recording = _check_recording(sim, :init!, trace, log_signals, log_status, log_every, log_max)
    _check_origin(sim.model, :init!, t0)
    plan = resolve_condition(condition, sim.model.deployment.build, Float64)   # both refusals precede every write
    assert_total(plan, sim.model.deployment.build.structure, :init!)
    run_log = _reserve_log(sim, :init!, recording, log_signals, log_status, log_every, log_max)
    run_trace = _reserve_trace(sim, :init!, Pair{String,Vector{Symbol}}[], trace)
    _open_run!(sim, run_log, run_trace, nothing, Pair{String,Vector{Symbol}}[], nothing, 0, 0)
    _reset_periphery!(sim)
    init!(sim.model, plan; t0, hooks = LoopHooks(sim, sim.data_plane.roster, nothing, NONE_IGNORED))
    # taken after boundary zero, so a throw inside it leaves no header
    # (§11.5, D-274)
    trc = sim.run.trace
    trc === nothing ||
        (trc.header = Checkpoint(checkpoint(sim.model), sim.run.frame, sim.run.boundary))
    @atomic :release sim.run.opened = true   # the door's last write (D-527)
    nothing
end

# Design: §12.4, §12.6, §13.4, D-273, D-274, D-319, D-429.
"""
    checkpoint(sim::Simulation) -> Checkpoint

Return the simulation's state at the [frame top](@ref g-frame) its clock rests
on, with the run's two counters.

A [checkpoint](@ref g-checkpoint) is a [`Checkpoint`](@ref), whose docstring
lists the state and the two counters.

[`restore!`](@ref) puts it back. To write a [condition](@ref g-condition) onto a
stopped run, use [`overlay!`](@ref).

`checkpoint` is legal while the simulation is `initialized` or `stopped`, its
[stores](@ref g-store) committed and consistent. It is refused as
`ServiceLifecycle` while `built`, `running` or `errored`. It is refused as
`CheckpointMidFrame` with the clock off a frame top. A stop at a
[localized](@ref g-localized) event time [`t*`](@ref g-t) leaves the clock
inside the frame. A frame cut by a throw, an
[interrupt](@ref g-operator-interrupt) included, leaves the simulation
`errored`.
"""
function checkpoint(sim::Simulation)
    _assert_at_rest(sim, :checkpoint)
    Checkpoint(checkpoint(sim.model), sim.run.frame, sim.run.boundary)
end

# Design: §12.6, §13.4, D-274, D-429.
# The lifecycle alone. A `t*` stop leaves the clock inside a frame, and only
# the model's gate refuses that, so each caller reaches it before any write.
function _assert_at_rest(sim::Simulation, op::Symbol)
    lifecycle_state = lifecycle(sim)
    lifecycle_state in (:initialized, :stopped) || throw(DiagnosticError(ServiceLifecycle(
        op = op, status = lifecycle_state, legal = [:initialized, :stopped])))
    nothing
end

# Design: §12.6, D-223, D-261, D-273, D-429, D-527.
"""
    overlay!(sim::Simulation, condition = set(); trace = true, log_signals = true,
             log_status = true, log_every = 1, log_max = 65536) -> Nothing

Write a [condition](@ref g-condition) onto the simulation's state at rest, and
open a fresh run from the result.

The condition overwrites the [stores](@ref g-store) it names. Every other store,
the clock and the event [priors](@ref g-prior) are kept. The
[harmonic grid](@ref g-harmonic-grid) is kept too. A partial store entry merges
onto the current store. [Root-input](@ref g-root-input) entries are allowed,
with no need to cover every root input.

The overlaid state then settles. The [components](@ref g-component)'
`x_projection` hooks run and [events](@ref g-state-event) fire until none is
left to fire or the [firing budget](@ref g-firing-budget) stops them, but no
discrete output stage and no `s_update` runs. An overlaid discrete store is
therefore the state of the component's next [tick](@ref g-tick), and its held
output stays until that tick. An event the overlay moves into
[holding](@ref g-edge-semantics) fires at once, before the next integration
step.

The settling publishes one [snapshot](@ref g-snapshot) at the stopped run's `t`.
The new run's [trace header](@ref g-trace-header) is the
[checkpoint](@ref g-checkpoint) taken after it, so [`replay!`](@ref) reproduces
the overlaid trajectory with no record of the overlay. To change the inputs
rather than the state, use [`restore!`](@ref) followed by [`stage!`](@ref).

Like `restore!`, `overlay!` drops every [batch](@ref g-batch) still waiting, so
nothing staged before it reaches the new run. It also clears the
[stop word](@ref g-stop-word).

The five recording keywords are [`init!`](@ref)'s, and configure the run this
call opens.

`overlay!` is legal where [`checkpoint`](@ref) is, with the simulation
`initialized` or `stopped` and its clock on a published
[frame top](@ref g-frame). Otherwise it is refused as `ServiceLifecycle` or
`CheckpointMidFrame`. A recording keyword out of range is refused as
`ArgumentInvalid`. The condition resolves before anything is written, and one
that does not resolve is refused as `ConditionResolution`, `PathResolution`,
`DuplicateConditionLeaf` or `ConditionNodeMisuse`.

A throw inside the settling, an `InterruptException` included, arrives as a
`StepError` with host `:overlay`. It leaves the simulation `built` with no trace
header, as a failed [boundary zero](@ref g-boundary-zero) does. Any other throw
after the refusals, an interrupt included, also leaves the simulation `built`.
"""
function overlay!(sim::Simulation, condition = set(); trace = true, @nospecialize(log_signals = true),
                  log_status = true, log_every = 1, log_max = 65536)
    _assert_at_rest(sim, :overlay!)
    _assert_at_rest(sim.model, :overlay!)   # the clock, before any write; the plan method repeats it
    recording = _check_recording(sim, :overlay!, trace, log_signals, log_status, log_every, log_max)
    plan = resolve_condition(condition, sim.model.deployment.build, Float64;
                             base = _held_stores(sim.model.exec))   # the refusals precede every write
    run_log = _reserve_log(sim, :overlay!, recording, log_signals, log_status, log_every, log_max)
    run_trace = _reserve_trace(sim, :overlay!, Pair{String,Vector{Symbol}}[], trace)
    _open_run!(sim, run_log, run_trace, nothing, Pair{String,Vector{Symbol}}[], nothing,
               sim.run.frame, sim.run.boundary)
    _reset_periphery!(sim)
    sim.run.boundary -= 1   # the settling re-publishes the stopped run's last ordinal
    overlay!(sim.model, plan; hooks = LoopHooks(sim, sim.data_plane.roster, nothing, NONE_IGNORED))
    # taken after the settling, so a throw inside it leaves no header
    # (§11.5, D-429)
    trc = sim.run.trace
    trc === nothing ||
        (trc.header = Checkpoint(checkpoint(sim.model), sim.run.frame, sim.run.boundary))
    @atomic :release sim.run.opened = true   # the door's last write (D-527)
    nothing
end

# Design: §12.3, §12.6, §12.7, D-230, D-274, D-317, D-527.
# A checkpoint is taken after its boundary's publication, so its ordinal is one
# past that boundary's, and the step back re-publishes under the same ordinal.
"""Open a run from `cp` and copy its state back, publishing one snapshot."""
function _enter_checkpoint!(sim::Simulation, run_log::RunLog, run_trace::Union{Nothing,RunTrace},
                            cp::Checkpoint, inherited, feed)
    _open_run!(sim, run_log, run_trace, run_trace === nothing ? nothing : _detach(cp), inherited,
               feed, cp.frame, cp.boundary)
    _reset_periphery!(sim)
    sim.run.boundary -= 1
    _restore_state!(sim.model, cp.state; hooks = LoopHooks(sim, sim.data_plane.roster, nothing, NONE_IGNORED))
    @atomic :release sim.run.opened = true   # the door's last write (D-527)
    nothing
end

# Design: §9.2, §12.3, §12.6, D-230, D-261, D-274, D-318, D-319.
"""
    restore!(sim::Simulation, cp::Checkpoint; trace = true, log_signals = true,
             log_status = true, log_every = 1, log_max = 65536) -> Nothing
    restore!(sim::Simulation, model_state::ModelState{Float64}; trace = true,
             log_signals = true, log_status = true, log_every = 1,
             log_max = 65536) -> Nothing

Restore a [checkpoint](@ref g-checkpoint) into the simulation, and open a fresh
run from it.

To start again from a saved state, call [`checkpoint`](@ref), then `restore!`,
then [`run!`](@ref).

`restore!` drops every [batch](@ref g-batch) still waiting and clears the
[stop word](@ref g-stop-word). It opens a fresh run with the checkpoint as its [trace header](@ref g-trace-header), and copies the
state back. It then publishes one [snapshot](@ref g-snapshot) at the
checkpoint's `t`. The [input mode](@ref g-input-mode) returns to `:live`.

No [boundary zero](@ref g-boundary-zero) runs, so an event
[holding](@ref g-edge-semantics) at the checkpoint does not fire again. The
clock comes with the checkpoint, so the next [frame](@ref g-frame) is the
original's next frame and the [boundary](@ref g-boundary) ordinal continues the
original's count.

`restore!(sim, model_state)` takes a [`ModelState`](@ref) prepared on a
standalone [`Model`](@ref) into the simulation. It opens a fresh trajectory at
the frame the state's clock stands at. The restored boundary publishes under
ordinal 0, as boundary zero's does, since a standalone model published nothing
and there is no count to continue.

The five recording keywords are [`init!`](@ref)'s, and configure the run this
call opens.

`restore!` is legal where `init!` is. It is refused as `ServiceLifecycle` while
`running`, and once `errored`. A recording keyword out of range is refused as
`ArgumentInvalid`.

A checkpoint whose [fingerprint](@ref g-fingerprint) or deployment does not
match this simulation is refused as `CheckpointMismatch`, and one whose clock is
off its own grid as `CheckpointMidFrame`. These refusals are all collected into
one throw before any write. A `ModelState` taken at a scalar other than
`Float64` is refused as `CheckpointMismatch`.

A throw inside the copy or the publication arrives as a `StepError` with host
`:restore`, an `InterruptException` included, and leaves the simulation
`built`. Any other throw after the refusals, an interrupt included, also leaves
the simulation `built`.
"""
function restore!(sim::Simulation, cp::Checkpoint; trace = true, @nospecialize(log_signals = true),
                  log_status = true, log_every = 1, log_max = 65536)
    lifecycle_state = lifecycle(sim)
    lifecycle_state === :running && throw(DiagnosticError(
        ServiceLifecycle(op = :restore!, status = :running, legal = collect(STOPPED_SIM_LEGAL))))
    lifecycle_state === :errored && throw(DiagnosticError(
        ServiceLifecycle(op = :restore!, status = :errored, legal = collect(STOPPED_SIM_LEGAL))))
    recording = _check_recording(sim, :restore!, trace, log_signals, log_status, log_every, log_max)
    diags = Diagnostic[]
    _check_checkpoint!(diags, sim.model, cp.state)
    _check_grid!(diags, cp.state)
    isempty(diags) || throw(DiagnosticError(diags))
    run_log = _reserve_log(sim, :restore!, recording, log_signals, log_status, log_every, log_max)
    run_trace = _reserve_trace(sim, :restore!, Pair{String,Vector{Symbol}}[], trace)
    _enter_checkpoint!(sim, run_log, run_trace, cp, Pair{String,Vector{Symbol}}[], nothing)
    nothing
end

function restore!(sim::Simulation, model_state::ModelState{Float64}; trace = true,
                  @nospecialize(log_signals = true), log_status = true, log_every = 1, log_max = 65536)
    lifecycle_state = lifecycle(sim)
    lifecycle_state === :running && throw(DiagnosticError(
        ServiceLifecycle(op = :restore!, status = :running, legal = collect(STOPPED_SIM_LEGAL))))
    lifecycle_state === :errored && throw(DiagnosticError(
        ServiceLifecycle(op = :restore!, status = :errored, legal = collect(STOPPED_SIM_LEGAL))))
    recording = _check_recording(sim, :restore!, trace, log_signals, log_status, log_every, log_max)
    diags = Diagnostic[]
    _check_checkpoint!(diags, sim.model, model_state)
    k = _check_grid!(diags, model_state)   # the frame the state's clock sits inside
    isempty(diags) || throw(DiagnosticError(diags))
    run_log = _reserve_log(sim, :restore!, recording, log_signals, log_status, log_every, log_max)
    run_trace = _reserve_trace(sim, :restore!, Pair{String,Vector{Symbol}}[], trace)
    # a fresh trajectory at frame `k`, its restored boundary under ordinal 0
    _enter_checkpoint!(sim, run_log, run_trace, Checkpoint(model_state, k, 1),
                       Pair{String,Vector{Symbol}}[], nothing)
    nothing
end

# Design: D-319.
restore!(::Simulation, ::ModelState{T}; kw...) where {T} =
    throw(DiagnosticError(CheckpointMismatch(what = :scalar, expected = T, found = Float64)))

# Design: §14.8, D-319.
"""
    trim!(sim::Simulation, problem::TrimProblem; baseline = set(), t0 = 0,
          backend = LevenbergMarquardt()) -> TrimReport

Solve a trim problem on the simulation's model, and commit the solution through
`init!`.

`trim!` solves the [`TrimProblem`](@ref) on the simulation's [`Model`](@ref). A
solve that converges commits through `init!(sim, …)` at `t0`, so the commit
opens a fresh run and takes the [trace header](@ref g-trace-header) as
[`init!`](@ref) does. A solve that does not converge leaves the simulation as it
was, its lifecycle state included. The returned [`TrimReport`](@ref) says which
happened. The keywords mean what they mean on the model's method.

`trim!` is legal where `init!` is. It is refused as `ServiceLifecycle` while
`running`, and once `errored`. A second argument that is not a `TrimProblem` is
refused as `ArgumentInvalid`.

A throw of model code inside an evaluation of the search arrives as a
`StepError` with host `:trim`, and leaves the simulation as it was. A throw
inside the commit leaves it `built`. One inside the evaluation of the committed
state arrives as a `StepError` with host `:trim`, and leaves the commit in place
and the simulation `initialized`. No report is returned for any of the three. A
throw from the problem's own functions propagates as it is, and at the
committed state it leaves the commit in place.
"""
Base.@nospecializeinfer function trim!(sim::Simulation, problem::TrimProblem;
                                       @nospecialize(baseline = set()), t0 = 0,
                                       @nospecialize(backend = LevenbergMarquardt()))
    lifecycle_state = lifecycle(sim)
    lifecycle_state === :running && throw(DiagnosticError(ServiceLifecycle(
        op = :trim!, status = :running, legal = collect(STOPPED_SIM_LEGAL))))
    lifecycle_state === :errored && throw(DiagnosticError(ServiceLifecycle(
        op = :trim!, status = :errored, legal = collect(STOPPED_SIM_LEGAL))))
    origin = _check_origin(sim.model, :trim!, t0)
    _trim!(sim.model, problem, baseline, origin, backend,
           condition -> init!(sim, condition; t0 = origin))
end

trim!(sim::Simulation, other; kw...) = trim!(sim.model, other; kw...)

# Design: §14, §14.10, D-319.
"""
    linearize(sim::Simulation, tap_set::Taps; about = nothing,
              t0 = nothing) -> Linearization

Return the linearization of the simulation's model at an operating point.

By default the operating point is `checkpoint(sim)`, the simulation's state at
the [frame top](@ref g-frame) its clock rests on. `about`, a
[condition](@ref g-condition) with `t0` beside it, places the operating point
anywhere else. The query runs the model's method over that point and writes
nothing on the simulation. The keywords mean what they mean on the model's
method.

The default form is legal where [`checkpoint`](@ref) is. It is refused as
`ServiceLifecycle` unless the simulation is `initialized` or `stopped`. It is
refused as `CheckpointMidFrame` with the clock off a frame top. The `about` form
is legal where [`init!`](@ref) is. A second argument that is not a tap set from
[`taps`](@ref) is refused as `ArgumentInvalid`, and so is a `t0` without
`about`.

A throw of model code inside an evaluation arrives as a `StepError` with host
`:linearize`, and leaves the simulation as it was.
"""
function linearize(sim::Simulation, tap_set::Taps; about = nothing, t0 = nothing)
    _check_about_time(about, t0)
    # The gate runs before any resolution and names `linearize` for both forms,
    # which leaves `checkpoint` only the mid-frame refusal (§14).
    lifecycle_state = lifecycle(sim)
    legal = about === nothing ? [:initialized, :stopped] : collect(STOPPED_SIM_LEGAL)
    lifecycle_state in legal ||
        throw(DiagnosticError(ServiceLifecycle(op = :linearize, status = lifecycle_state,
                                               legal = legal)))
    operating_point = about === nothing ? checkpoint(sim).state : nothing
    _linearize(sim.model, tap_set, operating_point, about, t0)
end

linearize(sim::Simulation, other; kw...) = linearize(sim.model, other; kw...)

# Design: §12.7, Appendix C, D-101, D-217, D-317, D-319.
# The header's refusals throw before any record is read, since a record
# resolved through a schema the model contradicts reports noise.
"""
Compile `trc` into a `ReplayFeed` against this layout, or throw a
`DiagnosticError` of its refusals.
"""
function _compile_feed(sim::Simulation, trc::Trace, restore::Bool = true)
    faces = Symbol[f for (f, _) in sim.model.exec.act.layout.root_inputs]
    diags = Diagnostic[]
    _check_checkpoint!(diags, sim.model, trc.header.state)
    if !restore
        clock = sim.model.exec.clock
        trc.header.state.t₀ == clock.t₀ || push!(diags, CheckpointMismatch(
            what = :clock, name = :t₀, expected = trc.header.state.t₀, found = clock.t₀))
        feedable = trc.header.frame:(trc.frames - 1)  # the frames the simulation may stand at
        sim.run.frame in feedable || push!(diags, CheckpointMismatch(
            what = :clock, name = :frame, expected = feedable, found = sim.run.frame))
    end
    _check_schemas!(diags, faces, trc.schemas)
    isempty(diags) || throw(DiagnosticError(diags))
    records = _compile_records!(diags, sim, trc, faces)
    isempty(diags) || throw(DiagnosticError(diags))
    ReplayFeed(records, 1, trc.frames)
end

# Design: §10.4, §11.1, §11.5, §12.1, §12.4, §12.6, §12.7, §13.4, §13.5, D-218,
# D-219, D-260, D-261, D-268, D-269, D-274, D-451, D-527.
"""
    replay!(sim::Simulation, trc::Trace; to_boundary = nothing, to_time = nothing,
            pace = Inf, margin = 0.003, t_end = Inf, ignore_stop_requests = (),
            trace = true, log_signals = true, log_status = true, log_every = 1,
            log_max = 65536,
            restore = true) -> Nothing

Re-drive a recorded session through the ordinary loop, with the recording
supplying every [frame](@ref g-frame)'s inputs.

[Replay](@ref g-replay) differs from [`run!`](@ref) in two places only. It
starts from the [trace's header](@ref g-trace-header) as [`restore!`](@ref)
does. No [boundary zero](@ref g-boundary-zero) runs, so nothing is applied
twice. At each frame top, it applies the recording's [batches](@ref g-batch) for
that frame verbatim. It drops whatever a live writer stages into its
[staging cell](@ref g-staging-cell) during the replay, with a
`ReplayDiscardedStaging` warning at the frame top. A batch staged after the
last frame top is dropped at the halt, with the same warning. A batch staged
before the call is dropped silently, as under `restore!`. The replayed trajectory is
bit-identical to the recorded one. A paced replay is bit-identical to an unpaced
one.

The replay halts at the recording's end, or earlier at `to_boundary` or
`to_time`, always at a frame top. A replay that halts there ends `initialized`,
never `stopped`, so it can be inspected, stepped with [`step!`](@ref) or
continued with `run!`. A termination source that fires first ends it `stopped`,
like any run. A failure inside the loop ends it `errored`, rethrown when no
[device](@ref g-device) is [rostered](@ref g-roster) and logged when one is, as
under `run!`.

The recording stays attached after the call, in the `:replay`
[input mode](@ref g-input-mode). A later `step!` or `run!` goes on consuming the
records from the halt, and no advance runs past the recording's last frame. The
mode returns to `:live`, the recording detaching with it, when an advance halts
at that last frame. [`live!`](@ref) detaches it earlier.

Replay records a new [trace](@ref g-trace) that inherits the old header. Its
replayed prefix is bit-identical to the recording, and a live continuation
appends to it. Under `trace = false` nothing is re-recorded. Rostered devices
initialize, run and read [snapshots](@ref g-snapshot) as in any run, but their
writes are dropped.

`restore = false` attaches the recording to the simulation's state as it stands,
and restores nothing. It still opens a new run, with a new [log](@ref g-log) and
trace, and drops staged batches. The simulation must be `initialized`, at the
recording's `t₀`, and at a frame from the header's up to one short of the
recording's last. The records apply from the frame after its own. The new
trace's header is then this simulation's own [checkpoint](@ref g-checkpoint),
the state the replay starts from.

This form replays a modified model initialized under the authored
[condition](@ref g-condition), or seeks. To seek, `restore!` a checkpoint the
recording passed through, then replay from the next frame.

An event [boundary](@ref g-boundary) [localized](@ref g-localized) inside a
frame is reproduced, but a replay cannot halt there. A `to_time` between two
frame tops halts at the earlier one. `to_time` and `to_boundary` are mutually
exclusive.

When neither `t_end` nor `ignore_stop_requests` binds, the recording bounds the
replay. A live run that ignored some requests replays under the same
`ignore_stop_requests`.

`replay!` is refused as `ServiceLifecycle` while `running`, and once `errored`,
as `init!` is. Under `restore = false` it needs an `initialized` simulation, and
is refused as `MissingInit` when `built` and as `ServiceLifecycle` otherwise. A
keyword out of range, or both `to_boundary` and `to_time`, is refused as
`ArgumentInvalid`, and an ignored path that names no requester as
`StopRequestInvalid`.

A header that does not match this simulation is refused as `CheckpointMismatch`
or `ReplaySchemaMismatch` before any record is read. The records' own
mismatches, such as `ReplayUnknownFace`, are then collected into one throw.
Every refusal comes before any write.

# Keywords

- `to_boundary`: halt at the top of frame `k`, a frame index and not a
  snapshot's boundary ordinal, a whole number from the frame the replay starts
  at up to the recording's last.
- `to_time`: the same halt by time, at the last frame top at or before it,
  `k = ⌊(to_time − t₀)/h⌋` against the header's `t₀`.
- `pace`, `margin`: as for [`run!`](@ref).
- `t_end`, `ignore_stop_requests`: this replay's
  [stop policy](@ref g-stop-policy), as for `run!`, with the same defaults.
- `trace`, `log_signals`, `log_status`, `log_every`, `log_max`: as for
  [`init!`](@ref), with the same
  defaults.
- `restore`: `false` to attach the recording without restoring its header.
"""
function replay!(sim::Simulation, trc::Trace; to_boundary = nothing,
                 to_time = nothing, pace = Inf, margin = 0.003, t_end = Inf,
                 ignore_stop_requests = (),
                 trace = true, @nospecialize(log_signals = true), log_status = true, log_every = 1,
                 log_max = 65536, restore = true)
    control = sim.control
    if restore !== false     # a non-`Bool` is refused with the keywords below
        lifecycle_state = lifecycle(sim)
        lifecycle_state === :running && throw(DiagnosticError(
            ServiceLifecycle(op = :replay!, status = :running, legal = collect(STOPPED_SIM_LEGAL))))
        lifecycle_state === :errored && throw(DiagnosticError(
            ServiceLifecycle(op = :replay!, status = :errored, legal = collect(STOPPED_SIM_LEGAL))))
    else
        _assert_advanceable(sim, :replay!)   # the feed joins a trajectory in progress (§12.7)
    end
    recording = _check_recording(sim, :replay!, trace, log_signals, log_status, log_every, log_max,
                                 restore)
    p, margin_seconds = _pace_value(pace, :replay!), _margin_value(margin, :replay!)
    to_boundary === nothing || to_time === nothing ||
        throw(DiagnosticError(ArgumentInvalid(call = :replay!, reason = :both_given)))
    # The entry pass precedes the halt's range checks, so a halt beside a
    # simulation off the recording's clock is refused for the clock.
    feed = _compile_feed(sim, trc, restore)
    first_frame = restore ? trc.header.frame : sim.run.frame
    to_boundary === nothing || (to_boundary isa Integer && to_boundary ≥ first_frame &&
        to_boundary ≤ trc.frames) || throw(DiagnosticError(
            ArgumentInvalid(call = :replay!, reason = :range, argument = :to_boundary,
                            value = to_boundary)))
    if to_time !== nothing
        # Floored on the header's `t₀` and `Δt_frame`, unlike `t_end`, which
        # reaches or exceeds (§12.4, D-219). A plain floor without `_frame_at`'s
        # slack halts one boundary short.
        t₀, recorded = trc.header.state.t₀, trc.header.state.deployment
        to_time isa Real && isfinite(to_time) && to_time ≥ _origin_clock(t₀) &&
            _frames_fit(recorded, to_time, t₀) ||
            throw(DiagnosticError(ArgumentInvalid(call = :replay!, reason = :range,
                                                  argument = :to_time, value = to_time)))
        to_boundary = _frame_at(recorded, Float64(to_time), t₀)
        first_frame ≤ to_boundary ≤ trc.frames || throw(DiagnosticError(
            ArgumentInvalid(call = :replay!, reason = :range, argument = :to_time,
                            value = to_time)))
    end
    policy = _bind_policy(sim, t_end, ignore_stop_requests, :replay!)
    cp = restore ? trc.header : Checkpoint(checkpoint(sim.model), sim.run.frame, sim.run.boundary)
    run_log = _reserve_log(sim, :replay!, recording, log_signals, log_status, log_every, log_max)
    run_trace = _reserve_trace(sim, :replay!, trc.schemas, trace)
    # placed before the door's first write, so no run holds the feed unplaced (D-527)
    feed.next = something(findfirst(record -> record.frame > cp.frame, feed.records),
                          length(feed.records) + 1)
    _enter_checkpoint!(sim, run_log, run_trace, cp, trc.schemas, feed)
    upto = to_boundary === nothing ? trc.frames : Int(to_boundary)
    @atomic control.pace = p
    @atomic control.margin = margin_seconds
    _run_body!(sim, policy, upto, _t_end_frame(sim, policy.t_end))
    nothing
end

# Design: §12.6, §12.7, D-218, D-219, D-260.
"""
    live!(sim::Simulation) -> Nothing

Detach the rest of an attached recording, and set the
[input mode](@ref g-input-mode) to `:live`.

Nothing else changes. The trajectory stands at the [replay](@ref g-replay)'s
halt, and the run's [trace](@ref g-trace) keeps its header and the
[batches](@ref g-batch) it re-recorded. The next [`run!`](@ref) or
[`step!`](@ref) is therefore the live continuation from the replayed
[boundary](@ref g-boundary). Its inputs append to the replayed prefix, so the
session leaves one seamless recording of itself.

The input mode returns to `:live` on its own only at the recording's end.
`live!` abandons the rest instead. For example, interrupt a session at
`t = 110`, `replay!(sim2, trc; to_time = 100.0)`, inspect, `live!`, and fly the
last ten seconds again.

`live!` is legal only on an `initialized` simulation in the `:replay` mode. It
is refused as `MissingInit` when `built`, and as `ServiceLifecycle` while
`running`, `stopped` or `errored`. A simulation already `:live` is refused as
`ArgumentInvalid`, since it has no recording to drop.
"""
function live!(sim::Simulation)
    _assert_advanceable(sim, :live!)
    run = sim.run
    run.feed === nothing && throw(DiagnosticError(
        ArgumentInvalid(call = :live!, reason = :not_replaying)))
    run.feed = nothing
    nothing
end

# Design: §10.3, §10.4, §10.7, §11.1, §11.2, §11.3, §11.8, §12.1, §12.2, §12.4,
# §12.6, §13.4, §13.5, §13.6, D-218, D-255, D-260, D-268, D-269, D-310, D-316,
# D-317, D-445, D-449.
"""
    run!(sim::Simulation; pace = Inf, margin = 0.003, t_end = Inf,
         ignore_stop_requests = ()) -> Nothing

Advance the simulation [frame](@ref g-frame) by frame until a termination source
ends the run.

`run!` blocks its caller until the run ends. A frame applies the staged inputs
at its top, integrates one step and settles every [boundary](@ref g-boundary) it
reaches. It publishes a [snapshot](@ref g-snapshot) at each.

The run ends when one of three sources fires. The first is `t_end`, when the
frame that reaches it completes. The second is an honoured
[stop request](@ref g-stop-request) holding in a published snapshot. The third
is a stop through the [control plane](@ref g-control-plane), seen at a frame
top. A stop request ends the run at the boundary that published it, an event
boundary inside a frame included, and that snapshot is the final one. `t_end`
ends the run at the first frame top at or past it, in whole frames from `t₀`.

`run!` initializes each [rostered](@ref g-roster) [device](@ref g-device) as the
run starts and, unless its `init!` throws, gives it a task of its own. `run!`
shuts each one down once its loop has returned or thrown, or once its `init!`
has thrown. The loop itself runs on the [calling task](@ref g-calling-task). The
run leaves the simulation `stopped`, with the record that says why readable
through [`termination`](@ref).

In the `:replay` [input mode](@ref g-input-mode) the recording also bounds the
run. A run that reaches the recording's last frame halts there `initialized`,
with no [termination record](@ref g-termination-record), and the mode turns
`:live`.

A failure inside a frame leaves the simulation `errored` instead, the cause
kept on the record. A fault in the loop outside a frame leaves it `stopped`,
the cause kept on the record alike. With no device rostered, `run!` then rethrows the failure.
With one or more, it logs the failure and returns. Ctrl-C is a stop. The loop
holds it until the frame in flight has published, or catches it at a frame top
or during a pause, and it ends the run `stopped` with
`ControlRequestedStop(:interrupt)`. Only the throw Julia forces after repeated
Ctrl-C can cut a frame, and that frame is a failure like any other.

A `pace` of `Inf`, the default, never waits, and `1` is real time.
[`pace!`](@ref) and [`margin!`](@ref) retune the pace and the margin during the
run.

`t_end` and `ignore_stop_requests` declare this call's
[stop policy](@ref g-stop-policy) alone, validated per call. The default
`ignore_stop_requests = ()` honours every request. A live run with `t_end = Inf`
and no honoured request ends only through the control plane, Ctrl-C included. It
is allowed, and the loop reports `UnboundedRun` into its own
[diagnostic cell](@ref g-diagnostic-cell).

The pace inserts wall time between frames and nothing else, so a paced run is
bit-identical to an unpaced one. A frame that overruns leaves
[debt](@ref g-pacing), and debt past five frames' budget is forgiven with a
`DebtReanchor` warning in the loop's cell. Every snapshot's
[status](@ref g-framework-status) carries the pacer's record.

With fewer threads than rostered devices plus one, the loop reports
`ThreadBudget` into its cell.

`run!` needs an `initialized` simulation. It is refused as `MissingInit` when
`built`, since [`init!`](@ref) or another call that opens a run must come first,
and as `ServiceLifecycle` when `running`, `stopped` or `errored`. A keyword out
of range is refused as `ArgumentInvalid`, and an ignored path that names no
requester as `StopRequestInvalid`.

# Keywords

- `pace`: simulated seconds per wall-clock second, a positive real.
- `margin`: the seconds of each pacing wait spent spinning rather than sleeping,
  a non-negative real.
- `t_end`: the time at which this advance ends the run, a non-negative real
  within the frame range from `t₀`, or `Inf`.
- `ignore_stop_requests`: the stop requests this advance does not honour, `:all`
  or an iterable of the requesting [components](@ref g-component)' paths.
"""
function run!(sim::Simulation; pace = Inf, margin = 0.003, t_end = Inf,
              ignore_stop_requests = ())
    _assert_advanceable(sim, :run!)
    p, margin_seconds = _pace_value(pace, :run!), _margin_value(margin, :run!)
    policy = _bind_policy(sim, t_end, ignore_stop_requests, :run!)
    # A `:replay` run is bounded by the recording, so the warning would be false
    # there (D-218).
    requesters = sim.model.exec.act.layout.requesters
    mode(sim) === :live && isinf(policy.t_end) && all(r -> r.path in policy.ignored, requesters) &&
        report_cell!(sim.data_plane.loop_diag, UnboundedRun(policy.t_end, copy(policy.ignored)))
    @atomic sim.control.pace = p
    @atomic sim.control.margin = margin_seconds
    # unbounded, since a live run ends only by a §13.5 source; `_run_body!`
    # caps a replaying one by the recording (D-218)
    _run_body!(sim, policy, typemax(Int), _t_end_frame(sim, policy.t_end))
    nothing
end

# Design: §12.7, D-218.
"""`upto` capped at the recording's last frame while a recording is attached."""
function _replay_bound(sim::Simulation, upto::Int)
    feed = sim.run.feed
    feed === nothing ? upto : min(upto, feed.frames)
end

# Design: §12.6, §12.7, D-218, D-260.
# Callers skip it on an errored exit, which leaves the recording attached.
"""Detach the recording once the run has consumed its last frame."""
function _settle_mode!(sim::Simulation)
    run = sim.run
    feed = run.feed
    feed === nothing && return nothing
    run.frame ≥ feed.frames && (run.feed = nothing)
    nothing
end

# Design: §10.7, §11.1, §11.3, §12.2, §12.4, §12.6, §12.7, §13.4, §13.5, §13.6,
# D-101, D-201, D-203, D-218, D-261, D-268, D-269, D-310, D-316, D-317.
# The run reads its own copy of the roster, never `plane.roster`, which only
# the doors publish with.
"""
Run from the freeze to the terminal store, rethrowing a loop failure when the
roster is empty and logging it otherwise.
"""
function _run_body!(sim::Simulation, policy::StopPolicy, upto::Int, t_end_frame::Int)
    plane, control = sim.data_plane, sim.control
    upto = _replay_bound(sim, upto)
    roster = RosterEntry[]                    # the run's roster, filled at the freeze below
    source, cause = nothing, nothing          # `cause`: the loop's throw, stored first
    logged_cause = nothing                    # the cause, its backtrace if taken, when not rethrown
    # the interrupt arm below reads these four
    live, tasks = RosterEntry[], nothing
    returned, tail_ran = false, false
    pacer = Pacer()                           # this call's schedule and counters (D-269)
    try
        # The freeze is the `try`'s first statement, so an interrupt past it
        # meets the masked bookkeeping and never leaves the lifecycle `running`
        # (§12.4).
        @atomic :release control.running = true
        @atomic control.stop_issuer = nothing # ahead of any safepoint: the arm reads the word
        append!(roster, plane.roster)         # read once (§11.3)
        report_thread_budget!(plane, roster, Threads.nthreads())
        _init_devices!(sim, roster, live)
        @atomic control.stopped = false
        # Masked, so a deferred interrupt raises with every task spawned and
        # registered, and the tail can join them (§12.4).
        Base.sigatomic_begin()
        tasks = _spawn!(live)
        _register_tasks!(plane, live, tasks)
        Base.sigatomic_end()
        try
            source = _advance!(sim, policy.ignored, upto, t_end_frame, roster, pacer)
            returned = true
        catch err
            # stored before the `finally`, whose wait an interrupt can cut
            err isa InterruptException || (cause = err)
            rethrow()
        finally
            _finish!(sim)                     # tail (1)–(2), even off a loop-side throw
            tail_ran = true
            _tail!(sim, live, tasks)          # tail (3)–(5)
        end
    catch err
        loop_failure = nothing                # the loop's throw and its backtrace, from the arm below
        if err isa InterruptException
            # An interrupt outside the unmask points is a stop, never a
            # `LoopError` (§12.4, D-268). A tail not yet run runs here unmasked,
            # so a later interrupt still collapses its joins.
            while true                        # an interrupt arriving within the head
                try                           # raises at its unmask: the head reruns
                    Base.sigatomic_begin()
                    returned || (source = ControlRequestedStop(something((@atomic control.stop_issuer), :interrupt)))
                    returned || _request_stop!(control, :interrupt)
                    Base.sigatomic_end()
                    break
                catch err                     # rebinds the outer `err`; nothing below reads it
                    err isa InterruptException || rethrow()
                end
            end
            if !tail_ran
                # `_tail!`'s own collapse covers only its lines, so a retry
                # resumes where an interrupt cut the steps, `_finish!` being
                # idempotent (§12.4).
                direct_releases = 0           # entries of `live` the direct release shut down
                joins_settled = false         # `_tail!` returned: every join done or reported
                while true
                    try
                        _finish!(sim)
                        if tasks === nothing  # nothing was spawned: release each entry here
                            for i in direct_releases+1:length(live)
                                _shutdown!(live[i])
                                direct_releases = i
                            end
                        elseif !joins_settled
                            _tail!(sim, live, tasks)
                            joins_settled = true
                        end
                        break
                    catch err                 # rebinds the outer `err`; nothing below reads it
                        err isa InterruptException || rethrow()
                    end
                end
            end
        else
            # an interrupt after this store propagates raw out of `run!`, the run
            # landed `errored` with its record written, the disposition skipped
            cause = err                       # first: the backtrace allocates, a safepoint
            loop_failure = (err, catch_backtrace())
        end
        if cause !== nothing
            # §13.4's disposition, by the roster (D-268): unattended, CI fails honestly
            isempty(roster) && rethrow(cause)
            # bare where an interrupt cut the inner `finally` and no backtrace was taken
            logged_cause = loop_failure === nothing ? cause : loop_failure
        end
    finally
        # The bookkeeping lands whatever arrives: masked, a raise deferred to
        # its end propagating raw, the simulation already terminal (§12.4, D-268).
        Base.sigatomic_begin()
        @atomic control.stopped = true
        _discard_late_staging!(sim, roster)   # §12.7: a replay's staging past its last top
        residue = _sweep_tail!(sim, roster)   # the run's last take (§11.8)
        empty!(plane.run_tasks)
        if cause !== nothing
            # assembled after the sweep, whose residue the record holds (D-203)
            error_source = LoopError(cause)
            sim.run.termination = _record(sim, policy, error_source, residue)
        else
            _settle_mode!(sim)                # §12.7's flip, at the halt (D-218)
            # with no source the budget ran out, and the run reads `initialized`
            if source !== nothing && lifecycle(sim) === :running
                sim.run.termination = _record(sim, policy, source, residue)
            end
        end
        @atomic :release control.running = false   # once, after the record and the model's flag
        # Last, so a throw out of the logging backend cuts only the
        # presentation, and masked, so a deferred interrupt raises after the
        # warnings (§12.4).
        _present_residue(residue)
        Base.sigatomic_end()
    end
    logged_cause === nothing ||
        @error "the run ended on a loop error; the cause is retained on termination(sim) (§13.5, §13.6)" *
               " and the simulation refuses every advance (§12.6)" exception = logged_cause
    nothing
end

# Design: §11.4, §11.8.
# The diagnostic cells are not touched, since what a writer reports while
# stopped waits for the first frame top's drain.
function _reset_accounts!(sim::Simulation, roster::Vector{RosterEntry})
    for entry in roster
        _reset!(entry.account)
    end
    _reset!(sim.data_plane.harness_account)
    _reset!(sim.data_plane.loop_account)
    nothing
end

# Design: §12.2.
# `threads` is an argument so a test can drive the check below the machine's
# count.
function report_thread_budget!(plane::DataPlane, roster::Vector{RosterEntry}, threads::Int)
    device_tasks = length(roster)
    threads < device_tasks + 1 &&
        report_cell!(plane.loop_diag, ThreadBudget(threads, device_tasks))
    nothing
end

_register_tasks!(plane::DataPlane, entries::Vector{RosterEntry}, tasks::Vector{Task}) =
    (for (entry, task) in zip(entries, tasks); plane.run_tasks[entry.id] = task; end; nothing)

# --- §12.4's run bracket: the init bracket, the tail and the sweep -----------

# Design: §11.1, §11.6, §12.4, D-268.
# Each entry joins `live` before its `init!` and leaves it once released, so an
# escaping interrupt leaves in `live` exactly the entries `run!`'s arm releases.
"""Run each entry's `init!` in roster order, and fill `live` with the entries to spawn."""
function _init_devices!(sim::Simulation, roster, live)
    for entry in roster
        push!(live, entry)
        try
            init!(entry.dev)
        catch err
            _shutdown!(entry)
            pop!(live)                        # released, so an interrupt in an arm can't repeat it
            if err isa InterruptException
                _request_stop!(entry.handle.control, :interrupt)   # the operator's stop (§12.4, D-268)
            else
                # addressed by the entry: no task holds a handle yet (§12.4)
                report!(entry, DeviceCrash(err, entry.should_abort))
                entry.should_abort && stop!(entry.handle)
            end
        end
    end
    nothing
end

# Design: §12.1, §12.3, §12.4, §13.6, D-268.
"""Set the sticky status, clear the pause and wake every waiter, idempotently."""
function _finish!(sim::Simulation)
    control = sim.control
    @atomic control.stopped = true
    @atomic control.paused = false
    lock(control.wake)
    try
        notify(control.wake)
    finally
        unlock(control.wake)
    end
    nothing
end

# Design: §12.4, D-198, D-203, D-268.
# An interrupt abandons the remaining joins at once, reports each unfinished
# task as the deadline does, and propagates nothing.
"""
Tail steps (3) to (5), `unblock!` per entry and then the joins under one
`join_timeout` deadline, each task past it reported as `DeviceJoinTimeout`.
"""
function _tail!(sim::Simulation, entries::Vector{RosterEntry}, tasks::Vector{Task})
    settled = 0                                 # entries the join has joined or reported
    try
        for entry in entries
            try
                unblock!(entry.dev)
            catch err
                err isa InterruptException && rethrow()
                @warn "unblock! of $(_who(entry)) threw; its task can now exit only " *
                      "through the join timeout (§12.4)" exception = (err, catch_backtrace())
            end
        end
        deadline = time() + sim.control.join_timeout
        for (i, (entry, task)) in enumerate(zip(entries, tasks))
            remaining = deadline - time()
            joined = istaskdone(task) ||
                (remaining > 0 &&
                 timedwait(() -> istaskdone(task), remaining; pollint = min(0.01, remaining)) === :ok)
            joined || _report_join_timeout!(sim, entry)
            settled = i
        end
    catch err
        err isa InterruptException || rethrow()
        # (5)'s abandonment, taken at once. A further interrupt cuts one report
        # short and the loop resumes past the entries settled, so none leaves.
        while true
            try
                for i in settled+1:length(tasks)
                    istaskdone(tasks[i]) || _report_join_timeout!(sim, entries[i])
                    settled = i
                end
                break
            catch err                           # rebinds the outer `err`; nothing below reads it
                err isa InterruptException || rethrow()
            end
        end
    end
    nothing
end

# Design: D-203.
function _report_join_timeout!(sim::Simulation, entry::RosterEntry)
    snapshot = _published(sim)                  # after init!, never nothing (§14.5)
    report_cell!(sim.data_plane.loop_diag,
                 DeviceJoinTimeout(_who(entry), sim.control.join_timeout,
                                   _seconds(snapshot.t), snapshot.boundary))
end

# Design: §11.8, D-201, D-203.
"""
Fold every writer's cell into its account a last time, and return as
`ResidueRecord`s what landed past the final frame top.
"""
function _sweep_tail!(sim::Simulation, roster)
    plane = sim.data_plane
    residue = ResidueRecord[]
    for entry in roster
        _fold!(entry.account, _handle(entry).diag_cell)
        _residue!(residue, _who(entry), entry.account)
    end
    _fold!(plane.harness_account, plane.harness_diag)
    _residue!(residue, "harness", plane.harness_account)
    _fold!(plane.loop_account, plane.loop_diag)
    _fold!(plane.loop_account, sim.model.frame_diag)   # the frame's own cell (§11.8, D-317)
    _residue!(residue, "loop", plane.loop_account)
    residue
end

# The account re-arms the shared empty (see `_writer_status`).
function _residue!(residue::Vector{ResidueRecord}, who::String, account::WriterAccount)
    isempty(account.recent) && _total(account.suppressed) == 0 && return nothing
    push!(residue, ResidueRecord(who, account.recent, account.suppressed))
    account.recent = EMPTY_RECENT
    account.suppressed = KindCounts()
    nothing
end

# Design: §12.4, D-201, D-203.
function _present_residue(residue::Vector{ResidueRecord})
    for record in residue
        for occurrence in record.recent
            @warn "$(nameof(typeof(occurrence))) from $(record.writer), past the final " *
                  "snapshot's account: $(message(occurrence))"
        end
        suppressed_count = _total(record.suppressed)
        suppressed_count > 0 &&
            @warn "$suppressed_count more suppressed occurrence(s) from $(record.writer) past " *
                  "the final snapshot's account (§11.8)"
    end
    nothing
end

# Design: §11.2, §11.4, §13.5, D-317.
# A door ignores nothing, since nothing reads `settled!`'s return there.
"""The simulation's `FrameHooks`, one per advance and one per door."""
struct LoopHooks{S<:Simulation} <: FrameHooks
    sim::S
    roster::Vector{RosterEntry}     # the run's (§11.3)
    pacer::Union{Nothing,Pacer}     # the run's, `nothing` under `step!` and every door (§10.7)
    ignored::Vector{String}         # the requester paths the advance ignores (D-547)
end

# Design: D-318.
_claimed_gate(::Model, ::LoopHooks, ::Symbol) = nothing

# Design: §10.2, §10.3, §11.2, §11.4, §13.4, §13.5, D-317, D-447, D-452.
# The index advances inside the frame's `try`, before the drain records at it,
# so after a cut frame it names that frame. The return, whether a batch reached
# the table, is the stepper's discontinuity.
function frame_top!(hooks::LoopHooks)
    hooks.sim.run.frame += 1
    drain!(hooks.sim, hooks.roster)
end

# Design: §11.2, §11.4, §13.4, §13.5, D-317.
# The model learns only whether an honoured request holds. The loop reads which
# one again off the snapshot.
settled!(hooks::LoopHooks) =
    (publish!(hooks.sim, hooks.roster, hooks.pacer);
     _stop_hit(hooks.sim, hooks.ignored) !== nothing)

# Design: §12.2, D-535.
# Not zero, a yield at every frame: one on the thread that runs Julia's event
# loop costs about 12 µs, and a frame of a small model a third of one.
"""The wall time between two yields of a loop without devices, in nanoseconds."""
const YIELD_INTERVAL_NS = 10_000_000

# The frame loop, shared by both advance entries (§12.6: a stepped frame is
# bit-identical to a run frame because this is the same code) — returns
# the §13.5 source, `nothing` exactly when the
# frame budget `upto` ran out, finite under `step!` and in `:replay`. The
# consultation order is normative (D-203; the recorded source of a boundary
# where two sources hold is the first in it): the stop word at frame top
# (§12.1 — the loop never stops mid-frame, so a stop observed here leaves the
# last published boundary as the final snapshot, §12.4(1)); `t_end`'s frame
# completed; and the stop requests at every publication — the entry check first
# (a boundary-zero or authored condition already terminal advances nothing,
# §13.5), then after each frame's own publications, where a hit arrives as
# `frame!`'s `true` with the frame's remainder already abandoned, and the
# requester is read again off the snapshot the hook just published (D-261,
# D-317: never a field of the policy or the cursor). `ignored` is the
# policy's own paths, carried to the sampling read in the hooks (D-547).
# The frame top opens with the pause block, ahead of the stop word: the loop
# parks there while paused, and a stop wakes it onto the word's read, so a
# stop issued while paused ends the run with no further frame (§12.1, D-268).
# With devices rostered every frame yields at least once (§12.2, the unpaced
# case): the explicit yield is the co-resident device tasks' scheduling slot.
# Without devices a frame top yields once per `YIELD_INTERVAL_NS`, for the task
# that spawned the run.
# The pacer (§10.7, D-269), `nothing` from `step!`, which never waits, is
# anchored as the loop starts, re-anchored when the pause block parked (the
# un-pause clears its debt), and waits after the yield for the frame's
# deadline, the coarse phase's `sleep` a further unmask point. It reads the
# control plane at frame top alone, so a stop or pause issued during its wait
# lands at the next frame top.
#
# §12.4's mask (D-268): delivery is deferred from the drain through the
# frame's last publication, the frame's `try` inside the mask, so an operator
# interrupt never lands mid-boundary. The unmask points are the mask's end,
# after the frame counted and its requests were read, and the unmasked frame top,
# the pause block, the yield and the pacer's wait among them; one `try` per
# iteration holds both, entered unmasked. Caught there, the interrupt yields
# to a request the publication found holding (§13.5's order) and otherwise sets
# the `:interrupt` stop. A frame that throws arrives as the `StepError` the
# model's catch built, still masked, then unmasks: its throw is the
# disposition, a pending interrupt is consumed, and the run ends `errored`
# (§12.4, §13.4). A bare interrupt reaching the arm is therefore a raise at an
# unmask point, or a forced one outside the frame's `try`, and ends the run as
# a stop. On Julia 1.13 every `try` exit, normal or not,
# restores the sigatomic count its entry saw, so the mask's two ends sit
# outside the frame's `try`. The count is per task. A spawned task starts at
# 0, and a masked lock wait leaks nothing to the thread's next task. A mask is
# verified by reading the count after every exit path, with no enclosing `try`.
function _advance!(sim::Simulation, ignored::Vector{String}, upto::Int,
                   t_end_frame::Int, roster::Vector{RosterEntry}, pacer::Union{Nothing,Pacer})
    plane, control, clock, run = sim.data_plane, sim.control, sim.model.exec.clock, sim.run
    Δt_frame = Float64(sim.model.deployment.Δt_frame)
    hooks = LoopHooks(sim, roster, pacer, ignored)   # one per advance (D-317)
    advanced = 0
    last_yield = time_ns()
    requester = _stop_hit(sim, ignored)
    requester === nothing || return ModelRequestedStop(requester)
    pacer === nothing || anchor!(pacer, _seconds(clock.t), @atomic control.pace)   # the run's first
    while true
        failure = nothing                     # the failed frame's throw, once caught
        try
            parked = wait_resume!(control)    # the pause block: an unmask point (§12.4)
            pacer === nothing || !parked || isinf(pacer.pace) ||   # un-pause re-anchors (§10.7)
                reanchor!(pacer, _seconds(clock.t), @atomic control.pace)
            issuer = @atomic control.stop_issuer
            issuer === nothing || return ControlRequestedStop(issuer)
            run.frame < t_end_frame || return EndTimeReached()
            run.frame < upto || return nothing
            if !isempty(roster) || time_ns() - last_yield ≥ YIELD_INTERVAL_NS
                yield()
                last_yield = time_ns()
            end
            pacer === nothing ||              # the pacer's wait: an unmask point (§12.4)
                wait_deadline!(control, pacer, plane.loop_diag, _seconds(clock.t), Δt_frame)
            Base.sigatomic_begin()                 # §12.4: masked across the boundary sequence
            try
                # A batch taken at frame `k`'s top is recorded at `k` (§11.5,
                # D-317). A frame after the advance's first continues the last
                # one, with nothing written in between (D-447).
                hit = run_frame!(sim.model, run.frame + 1, hooks, advanced > 0)
                # the snapshot the hook sampled is the latest, so the read repeats
                # it (§13.5, D-317)
                requester = hit ? _stop_hit(sim, ignored) : nothing
                # a frame counts once it has published a boundary — which a `t*`
                # stop hit has done, its remainder abandoned
                advanced += 1
            catch err
                # The frame's throw is the disposition (§12.4, §13.4). It
                # crosses the unmask in `failure`, so a pending raise landing in
                # the arm below throws it, and the run ends errored.
                failure = err
                Base.sigatomic_end()
                rethrow(failure)                   # the model's backtrace kept
            end
            Base.sigatomic_end()                   # the mask's end: a deferred raise lands here
        catch err
            err isa InterruptException || rethrow()
            # a frame that failed with the interrupt pending ends errored under
            # its own `StepError`, the interrupt consumed (§12.4, §13.4, D-268)
            failure === nothing || throw(failure)
            # `requester` is this frame's where the raise came at the mask's end,
            # and `nothing` at the frame top, a holding request having returned
            return _interrupt_source(control, requester)
        end
        requester === nothing || return ModelRequestedStop(requester)
    end
end

# Design: §12.4, D-268.
"""The source an interrupt caught in the frame loop records, a holding `requester` first."""
function _interrupt_source(control::Control, requester::Union{Nothing,Requester})
    requester === nothing || return ModelRequestedStop(requester)
    _request_stop!(control, :interrupt)
    ControlRequestedStop(something(@atomic control.stop_issuer))
end

# Design: §11.4, §12.4, §12.6, §12.7, §13.4, §13.5, §13.6, D-218, D-255, D-268,
# D-269, D-316.
"""
    step!(sim::Simulation; frames = nothing, t_plus = nothing, t_end = Inf,
          ignore_stop_requests = ()) -> Int

Advance the simulation by whole [frames](@ref g-frame), synchronously, and
return the number of frames advanced.

Each frame runs exactly as under [`run!`](@ref), so a stepped simulation is
bit-identical to the same frames under `run!`. The staged inputs still apply at
each frame's top, so `stage!(sim, …)`, then `step!`, then `latest(sim)` drives a
model and checks its response one step at a time.

`step!` never waits for the pacer, and the pacer record of its
[snapshots](@ref g-snapshot) reads `Inf` and zeros. It spawns no
[device](@ref g-device) task and initializes no device, but a
[batch](@ref g-batch) staged into a [rostered](@ref g-roster) device's cell
while stopped is applied as usual.

Between calls the simulation stays `initialized`, so `run!` may follow,
continuing from the current [boundary](@ref g-boundary). The run stays open, so
[`attach!`](@ref) and [`detach!`](@ref) are refused there.

A termination source that fires inside the call ends the run there. The
simulation is left `stopped` with its
[termination record](@ref g-termination-record) set, and `step!` returns the
frames advanced, the stopping frame counted. A stop inside the last frame
requested returns the full count, so read [`lifecycle`](@ref) to detect a stop.
A failure inside the loop leaves the simulation `errored`, and `step!` always
rethrows it. Ctrl-C is a stop, with the one exception [`run!`](@ref) names, a
frame cut by the throw repeated Ctrl-C forces.

In the `:replay` [input mode](@ref g-input-mode) the frames take their inputs
from the recording, which bounds the advance. A `step!` past its end advances
only to the last recorded frame, returns fewer frames than asked and turns the
mode `:live`.

`step!` advances one frame when neither `frames` nor `t_plus` is given. The two
are mutually exclusive.

`step!` needs an `initialized` simulation, as `run!` does. It is refused as
`MissingInit` when `built`, and as `ServiceLifecycle` otherwise. Both `frames`
and `t_plus`, or either out of range, is refused as `ArgumentInvalid`, and an
ignored path that names no requester as `StopRequestInvalid`.

# Keywords

- `frames`: the number of frames to advance, an integer of at least 1 that keeps
  the frame index within the last frame the run may take.
- `t_plus`: the duration to advance, a positive finite real within the frame
  range, in whole frames until the boundary time first covers it.
- `t_end`, `ignore_stop_requests`: this advance's
  [stop policy](@ref g-stop-policy), as for [`run!`](@ref), with the same
  defaults, validated per call.
"""
function step!(sim::Simulation; frames = nothing, t_plus = nothing,
               t_end = Inf, ignore_stop_requests = ())
    control = sim.control
    _assert_advanceable(sim, :step!)
    # own keywords first, then the policy, then the write: `replay!`'s order too
    frames === nothing || t_plus === nothing ||
        throw(DiagnosticError(ArgumentInvalid(call = :step!, reason = :both_given)))
    if t_plus === nothing
        # bounded by the last frame the run may take, so the sum below never
        # wraps (§12.6, D-445, D-450)
        frame_count = frames === nothing ? 1 : frames
        frame_count isa Integer &&
            1 ≤ frame_count ≤ _last_frame(sim.model) - sim.run.frame ||
            throw(DiagnosticError(ArgumentInvalid(call = :step!, reason = :range,
                                                  argument = :frames, value = frame_count)))
        frame_count = Int(frame_count)
    else
        # Checked as the frame index it lands on before the conversion, then as
        # the frames it runs, which count from the clock under their own slack
        # and can pass the bound's frame (§12.6, D-450).
        t = sim.model.exec.clock.t                  # the frame top the duration counts from
        t_plus isa Real && isfinite(t_plus) && t_plus > 0 &&
            _frames_fit(sim.model, t + t_plus) ||
            throw(DiagnosticError(ArgumentInvalid(call = :step!, reason = :range,
                                                  argument = :t_plus, value = t_plus)))
        frame_count = max(1, _frames_to(sim.model.deployment, t + Float64(t_plus), t))
        frame_count ≤ _last_frame(sim.model) - sim.run.frame ||
            throw(DiagnosticError(ArgumentInvalid(call = :step!, reason = :range,
                                                  argument = :t_plus, value = t_plus)))
    end
    policy = _bind_policy(sim, t_end, ignore_stop_requests, :step!)
    t_end_frame = _t_end_frame(sim, policy.t_end)
    roster = sim.data_plane.roster            # fixed until the next door, so not copied (D-522)
    source, advanced, cause = nothing, 0, nothing
    returned = false
    try
        # the freeze holds within the call; first in the `try`, as in `_run_body!`
        @atomic :release control.running = true
        upto = _replay_bound(sim, sim.run.frame + frame_count)
        first_frame = sim.run.frame
        source = _advance!(sim, policy.ignored, upto, t_end_frame, roster, nothing)
        advanced = sim.run.frame - first_frame
        returned = true
    catch err
        if err isa InterruptException
            # A stop, as in `_run_body!` (§12.4, D-268). A second interrupt in
            # the stop request leaves `source` unset and the call `initialized`
            # with the word set, so the next `step!` ends at once.
            if !returned
                _request_stop!(control, :interrupt)
                source = ControlRequestedStop(something(@atomic control.stop_issuer))
            end
        else
            cause = err                       # stored first; the record is assembled
            rethrow()                         # below, after the sweep (D-203)
        end
    finally
        Base.sigatomic_begin()                # masked bookkeeping, as `run!`'s (§12.4, D-268)
        _discard_late_staging!(sim, roster)   # §12.7: ahead of the flip, as in `_run_body!`
        residue = nothing                     # an open run sweeps nothing
        if cause !== nothing                  # §13.6, the stepped entry: same tail,
            _finish!(sim)                     # deviceless — waits woken, accounts swept
            residue = _sweep_tail!(sim, roster)
            # the model's catch already marked it not consistent, which reads `errored` (D-527)
            sim.run.termination = _record(sim, policy, LoopError(cause), residue)
        else
            _settle_mode!(sim)                # §12.7's flip, at the halt (D-218)
            if source !== nothing             # a §13.5 source fired inside the call:
                _finish!(sim)                 # the deviceless §12.4 tail, then terminal
                residue = _sweep_tail!(sim, roster)
                sim.run.termination = _record(sim, policy, source, residue)
            end                               # otherwise the run stays open: `initialized`
        end
        @atomic :release control.running = false   # once, after the record and the model's flag
        residue === nothing || _present_residue(residue)   # last, as in `_run_body!` (§12.4)
        Base.sigatomic_end()
    end
    advanced
end

# Design: §12.1, §12.4, §12.4(2), D-203, D-522.
"""
    stop!(sim::Simulation) -> Nothing

Request a stop of the running loop, issued by the calling code, from any task.

`stop!` sets the [stop word](@ref g-stop-word). The [frame](@ref g-frame) in
flight completes and publishes. The loop then sees the word at the next frame
top and shuts the run down, with no further [boundary](@ref g-boundary). A loop
waiting in a pause is woken and ends at that frame top with no further frame.
The source of the [termination record](@ref g-termination-record) is then
`ControlRequestedStop(:code)`. A [device](@ref g-device) issues the same stop
through its [`DeviceHandle`](@ref), with `stop!(handle)`.

The first issuer wins, so a later stop changes nothing. On a `stopped`
simulation `stop!` has no effect, since the word is cleared before the next run
starts. A stop issued before [`run!`](@ref) is dropped too, since `run!` clears
the word as it starts. One issued before [`step!`](@ref) ends that call at once,
with 0 frames advanced and the simulation `stopped`, since `step!` never clears
the word. Calling `stop!(sim)` and then `step!(sim)` therefore closes an open run
without advancing it.
"""
stop!(sim::Simulation) = _request_stop!(sim.control, :code)

# Design: §12.1, D-268.
"""
    pause!(sim::Simulation) -> Nothing

Pause the loop at the start of its next [frame](@ref g-frame), from any task and
in any lifecycle state.

`pause!` sets the pause flag of the [control plane](@ref g-control-plane). The
loop reads it at each frame top and waits there, the frame in flight completed
and published, until [`resume!`](@ref) or a stop. A `pause!` before
[`run!`](@ref) starts the run paused at its first frame top, and [`step!`](@ref)
waits the same way. `run!`, `replay!` or a stopping `step!` clears the flag as
it shuts down. A call that opens a run keeps the flag, so `pause!` then `init!`
then `run!` starts paused.
"""
pause!(sim::Simulation) = (@atomic sim.control.paused = true; nothing)

# Design: §12.1, D-268.
"""
    resume!(sim::Simulation) -> Nothing

Clear the pause flag and wake a loop waiting at the start of its
[frame](@ref g-frame), from any task.

`resume!` is legal in any lifecycle state. With no loop waiting it only clears
the flag, which cancels a pending `pause!`. See [`pause!`](@ref).
"""
function resume!(sim::Simulation)
    control = sim.control
    @atomic control.paused = false
    lock(control.wake)
    try
        notify(control.wake)
    finally
        unlock(control.wake)
    end
    nothing
end

# Design: §12.1, D-268.
"""
    paused(sim::Simulation) -> Bool

Return whether the pause flag is set.

`paused` is legal in every lifecycle state. [`pause!`](@ref) sets the flag, and
[`resume!`](@ref) clears it.
"""
paused(sim::Simulation) = @atomic sim.control.paused

# Design: §10.7, §12.1, D-269.
"""
    pace!(sim::Simulation, p) -> Nothing

Set the pace, in simulated seconds per wall-clock second, from any task and in
any lifecycle state.

`p` is a positive real, `Inf` turning [pacing](@ref g-pacing) off. Anything else
is refused as `ArgumentInvalid`.

The loop reads the pace at each [frame top](@ref g-frame) and applies it
forward, so a change made during a frame's wait takes effect at the next frame
top. [`run!`](@ref) and [`replay!`](@ref) write their own `pace` keyword as they
start, and [`step!`](@ref) never waits, whatever the pace.
"""
pace!(sim::Simulation, p) = (@atomic sim.control.pace = _pace_value(p, :pace!); nothing)

# Design: §10.7, §12.1, D-269.
"""
    margin!(sim::Simulation, m) -> Nothing

Set the margin, the seconds of each [pacing](@ref g-pacing) wait spent spinning
rather than sleeping, from any task.

`m` is a non-negative real, `0` for pure sleep and `Inf` for pure spin. Anything
else is refused as `ArgumentInvalid`.

`margin!` is legal in any lifecycle state. The margin tunes how a wait is spent,
never when it ends, so a change during a run leaves the pacing schedule as it
was.
"""
margin!(sim::Simulation, m) =
    (@atomic sim.control.margin = _margin_value(m, :margin!); nothing)

# Design: §10.7, D-269.
"""
    pace(sim::Simulation) -> Float64

Return the pace, in simulated seconds per wall-clock second.

`pace` reads the [control plane](@ref g-control-plane), and is legal in every
lifecycle state. [`pace!`](@ref) sets it.
"""
pace(sim::Simulation) = @atomic sim.control.pace

# Design: §10.7, D-269.
"""
    margin(sim::Simulation) -> Float64

Return the margin, the seconds of each [pacing](@ref g-pacing) wait spent
spinning rather than sleeping.

`margin` reads the [control plane](@ref g-control-plane), and is legal in every
lifecycle state. [`margin!`](@ref) sets it.
"""
margin(sim::Simulation) = @atomic sim.control.margin

# --- the roster (§11.3): stopped-sim configuration -----------------------------

# Design: §11.1, §11.2, §11.3, §11.4, §11.6, §11.8, §12.4(6), §14.4, D-232,
# D-250, D-522.
"""
    attach!(sim::Simulation, dev::AbstractDevice, new_binding::AbstractBinding;
            should_abort::Bool = false) -> DeviceHandle

Add a [device](@ref g-device) to the [roster](@ref g-roster) under a
[binding](@ref g-binding), and return the device's handle.

The roster is fixed from the call that opens a run until the run ends. `attach!`
is therefore legal only while the simulation is `built` or `stopped`. It
registers the device and spawns nothing. The device's task starts with the next
[`run!`](@ref) or [`replay!`](@ref).

To attach in the middle of a session, take a [`checkpoint`](@ref), close the run
with [`stop!`](@ref) and [`step!`](@ref), attach, and continue with
[`restore!`](@ref). `restore!` drops every [batch](@ref g-batch) still waiting
and opens a new [log](@ref g-log) and [trace](@ref g-trace), so read the old
ones before it and stage after it.

The binding declares the device's sides. On the input side, the device's
[claim](@ref g-claim) is what the binding's [`claims`](@ref) returns, or, for a
binding declaring `is_greedy`, every [face](@ref g-face) no other device has
claimed at this moment. The faces `stage!(sim, …)` may write shrink to what is
left unclaimed.

Attach a [greedy](@ref g-greedy-claim) device last. A second one gets an empty
claim, which is legal and warns `EmptyGreedyClaim`, into the device's
[diagnostic cell](@ref g-diagnostic-cell) and once as a logged warning.

On the output side, the binding's [`reads`](@ref) resolve against the build
here, so a binding that no longer matches its model fails at attach rather than
sending wrong values. An output-only binding claims nothing, and
`stage!(sim, …)` keeps every face.

The returned [`DeviceHandle`](@ref) is named by the device's stable id, and
carries what the device may do. It may read [snapshots](@ref g-snapshot), stage
writes and control the run. The device's `loop` receives the same handle.

With [`should_abort`](@ref g-should_abort) set, the device's loop returning, a
crash or a failed `init!` requests a stop. With it clear, the run continues
without the device's task, and its claim holds until [`detach!`](@ref).

`attach!` is refused as `ServiceLifecycle` while `initialized` or `running`, and
once `errored`, since no run follows an errored simulation. A binding or device
that breaks its contract is refused as `BindingContractMismatch` or
`DeviceContractMismatch`, and a device instance already on the roster as
`AlreadyAttached`. To rebind one, [`detach!`](@ref) it first. A claimed name
that is not a [root input](@ref g-root-input) face is refused as
`AttachUnknownFace`. A face another device already claims is refused as
`ClaimConflict`, a [selector](@ref g-selector) whose path names no
[component](@ref g-component) as `PathResolution`, and any other selector that
does not resolve as `ReadResolution`.

# Keywords

- `should_abort`: whether the device's departure also
  stops the run.
"""
function attach!(sim::Simulation, dev::AbstractDevice, new_binding::AbstractBinding;
                 should_abort::Bool = false)
    plane = sim.data_plane
    assert_configurable(sim, :attach!)
    check_binding(new_binding)
    check_device(dev, new_binding)
    for entry in plane.roster                          # identity, before claims (§11.3)
        entry.dev === dev && throw(DiagnosticError(AlreadyAttached(
            device = _typename(dev), incumbent = _who(entry),
            binding = _typename(binding(_handle(entry))))))
    end
    claim = is_input(new_binding) ?
        _claim(plane, sim.model.exec.act.layout, new_binding, _typename(dev)) : Symbol[]
    claim_diags = Diagnostic[]
    for face in claim                                 # claims: face exclusivity
        haskey(plane.claimedby.incumbents, face) && push!(claim_diags, ClaimConflict(
            face = face, device = _typename(dev), incumbent = plane.claimedby.incumbents[face]))
    end
    isempty(claim_diags) || throw(DiagnosticError(claim_diags))
    # The output side: reads → one gather, resolved before admission commits.
    gatherer = is_output(new_binding) ?
        _compile_binding_reads(reads(new_binding), typeof(new_binding),
                               sim.model.deployment.build) : nothing
    device_id = plane.next_id                             # assigned on admission alone: a
    plane.next_id += 1                             # rejected attach consumes no id
    writer = Writer(sim.model.exec.act.layout, claim)
    diag_cell = DiagCell(EMPTY_DIAG)                    # the device's diagnostic cell (§11.8)
    hazard = HazardSlot{typeof(sim.model.exec.table)}(nothing)   # scanned for the simulation's life
    handle = DeviceHandle("device $device_id ($(_typename(dev)))", new_binding, writer,
                          plane.claimedby, sim.control, plane.published, hazard,
                          _blank_snapshot(sim.model.exec.table, sim.model.deployment.build, 0),
                          diag_cell, gatherer, sim.model.deployment.build.structure,
                          sim.model.exec.act.layout, sim.control.counter, false)
    entry = RosterEntry(dev, device_id, _no_drain, should_abort, WriterAccount(), handle)
    reclaim!(plane, sim.model.exec.act.layout, RosterEntry[plane.roster; entry])
    push!(plane.hazards, hazard)
    if is_greedy(new_binding) && isempty(claim)
        # The entry's own cell holds the warning, which every status from the
        # first drain carries, and the logged line is presentation (§11.3,
        # §11.8, D-250).
        empty_claim = EmptyGreedyClaim(device = "device $device_id ($(_typename(dev)))",
                                       binding = _typename(new_binding))
        report_cell!(diag_cell, empty_claim)
        @warn logline(empty_claim)
    end
    handle
end

# Design: D-244, D-522.
"""
    detach!(sim::Simulation, dev::AbstractDevice) -> Nothing

Remove a [device](@ref g-device) from the [roster](@ref g-roster) and release
its [claim](@ref g-claim).

The [faces](@ref g-face) the device claimed return to the faces `stage!(sim, …)`
may write. A [batch](@ref g-batch) the device staged and the loop has not yet
applied is discarded. The [root inputs](@ref g-root-input) it fed keep their
last applied values. The device's id retires with its entry and is never reused.

The handle [`attach!`](@ref) returned stays valid for reads and for `stop!`. Its
`stage!` and `report!` are refused as `DeviceContractMismatch` from here on.

`detach!` is refused as `ServiceLifecycle` while `initialized` or `running`, and
once `errored`, as `attach!` is. A device not on the roster is refused as
`NotAttached`.
"""
function detach!(sim::Simulation, dev::AbstractDevice)
    plane = sim.data_plane
    assert_configurable(sim, :detach!)
    slot = findfirst(e -> e.dev === dev, plane.roster)
    slot === nothing && throw(DiagnosticError(NotAttached(
        device = _typename(dev), roster = [_who(e) for e in plane.roster])))
    handle = plane.roster[slot].handle
    reclaim!(plane, sim.model.exec.act.layout, deleteat!(copy(plane.roster), slot))
    @atomic :release handle.detached = true   # D-244
    nothing
end

# --- the data plane (§11): staging, the drain, publication ---------------------

# Design: §9.8, §11.1, §11.3, §11.4, §11.8, §12.7, D-192, D-451, D-492, D-494,
# D-498, D-546.
"""
    stage!(sim::Simulation, writes::Pair...) -> Nothing

Stage a [batch](@ref g-batch) of [root-input](@ref g-root-input) writes through
the [harness writer](@ref g-harness-writer), from any task at any moment.

Each write is a `"face" => value` pair naming a root input. Together the writes
form a batch. The harness writer never touches a live root input. The batch
waits in its [staging cell](@ref g-staging-cell) and is applied at the top of
the next [frame](@ref g-frame) the loop advances. A call that opens a run drops
it silently. Under the `:replay` [input mode](@ref g-input-mode) the frame top
discards it, and a batch that lands during an advance after its last frame top
is discarded as that advance ends. Batches merge, the newest value winning per
[face](@ref g-face), so a face not staged again keeps its pending value.

Each value must be exactly of its root input's declared type, since `stage!` never
converts. A `Float64` root input takes `1.0` and never `1`. A
[condition](@ref g-condition) does convert, so [`init!`](@ref) accepts a `1`
there. The pair's own type must name the value's type, so the pairs of a
`Dict{String,Any}` are rebuilt from their values, as in
`(k => v for (k, v) in dict)...`.

A call that stages up to 32 pairs, written out or splatted from a tuple,
allocates nothing when every write stands and each face is a `String`, a
`SubString{String}` or a `Symbol`. A key of another type may allocate as it
becomes a `Symbol`. The splat of a `Dict` or a `Vector` allocates at the
caller.

A face that names no root input, and a pair that does not name its root input's
type, are refused as `ArgumentInvalid`. The refusal names every such write of
the call, and nothing of the call is staged or recorded.

A face a [rostered](@ref g-roster) [device](@ref g-device)
[claims](@ref g-claim) lies outside the harness writer's
[surface](@ref g-write-surface). A write to it of the declared type is
discarded as `ClaimedFaceEntry` and recorded in the harness writer's
[diagnostic cell](@ref g-diagnostic-cell), not thrown to the caller. The rest of
the batch stands, unless another write refuses the call. A rostered
[greedy](@ref g-greedy-claim) device leaves the harness writer no face at all.

A device stages through its [`DeviceHandle`](@ref) against its own claim, where
every finding is recorded and none is refused.
"""
function stage!(sim::Simulation, writes::Vararg{Pair,N}) where {N}
    plane = sim.data_plane
    # The roster's lock from the read of the writer to the merge (D-498): a
    # roster change on another task recompiles the writer and replaces its cell.
    @lock plane.claimedby.lock stage_writes!(plane.harness, writes, plane.claimedby,
                                             plane.harness_diag, nothing,
                                             sim.model.exec.act.layout)
    nothing
end

# Design: §10.3, §10.4, §11.3, §11.4, §11.5, §11.8, §12.6, §12.7, D-176, D-260,
# D-274, D-317, D-447.
# Cells drain in attachment order, then the harness writer's, so the record
# reads the same way every time.
"""
Apply each staged batch at the frame top, or the recording's under a feed, and
return whether a batch reached the table.
"""
function drain!(sim::Simulation, roster::Vector{RosterEntry})
    plane = sim.data_plane
    # counted before any thunk runs, on both paths, since the count is the
    # ordinal each record takes (§11.5, D-260)
    trc = sim.run.trace
    trc === nothing || (trc.frames += 1)
    feed = sim.run.feed
    feed === nothing || return _replay_drain!(sim, roster, feed)
    wrote = false
    for entry in roster
        wrote |= entry.drain()::Bool
        _fold!(entry.account, _handle(entry).diag_cell)
    end
    wrote |= plane.harness_drain()::Bool
    _fold!(plane.harness_account, plane.harness_diag)
    _fold!(sim.data_plane.loop_account, sim.data_plane.loop_diag)
    _fold!(sim.data_plane.loop_account, sim.model.frame_diag)   # the frame's own cell (§11.8, D-317)
    wrote
end

# Design: §11.4, §11.8, §12.7, D-260, D-274, D-317.
# Every cell is still tried, in the same order, and the late discard waits out
# a stage in flight, so nothing accumulates behind the replay and a
# continuation starts clean.
"""
Drop every staged batch no stage holds, apply and re-record the recording's
batches for this frame, and return whether one applied.
"""
function _replay_drain!(sim::Simulation, roster::Vector{RosterEntry}, feed::ReplayFeed)
    plane, run = sim.data_plane, sim.run
    frame = run.frame                  # under the switch no trace holds it
    for entry in roster
        handle = _handle(entry)
        _discard_staged!(handle.writer, handle.diag_cell, run)
        _fold!(entry.account, handle.diag_cell)
    end
    _discard_staged!(plane.harness, plane.harness_diag, run)
    _fold!(plane.harness_account, plane.harness_diag)
    _fold!(sim.data_plane.loop_account, sim.data_plane.loop_diag)
    _fold!(sim.data_plane.loop_account, sim.model.frame_diag)   # the frame's own cell (§11.8, D-317)
    i, record_count = feed.next, length(feed.records)
    # `==` cannot strand the cursor, since the records are sorted by frame,
    # `replay!` starts the cursor past the frame the feed starts from, and the
    # loop visits each later frame once.
    trc = sim.run.trace
    while i ≤ record_count && feed.records[i].frame == frame
        feed.records[i].thunk(trc)
        i += 1
    end
    applied = i > feed.next          # a record reached the table (D-447)
    feed.next = i
    applied
end

# Design: §11.4, §12.7.
# Typed on the writer, as `_discard_late_batch!` is, so the dispatch here comes
# before the take. A stage in flight leaves its batch to the next top's discard.
# Both take the run, since a frame number is boxed at that dispatch.
"""Drop `writer`'s pending batch unless a stage holds it, and report its faces on `cell`."""
function _discard_staged!(writer::Writer, cell::DiagCell, run::Run)
    _try_pending!(writer.cell) && _discard_held!(writer, cell, run.frame)
    nothing
end

# Design: §11.4, §12.7.
"""Wait out a stage in flight, then drop `writer`'s pending batch, for the frame after the last."""
function _discard_late_batch!(writer::Writer, cell::DiagCell, run::Run)
    _wait_pending!(writer.cell) && _discard_held!(writer, cell, run.frame + 1)
    nothing
end

"""Drop the batch the caller holds busy in `writer`'s cell, and report its faces on `cell`."""
function _discard_held!(writer::Writer, cell::DiagCell, frame::Int)
    mask = _held_batch(writer.cell).mask
    _leave!(writer.cell, CELL_EMPTY)
    report_cell!(cell, ReplayDiscardedStaging(Symbol[writer.faces[i] for i in 1:length(mask)
                                                     if mask[i]],
                                              frame))
    nothing
end

# Design: §12.7, D-451.
# Callers run it after the tail's joins, which catches a device's exit path,
# and before the mode's flip, which detaches the feed.
"""Drop the batches staged past a replaying advance's last frame top."""
function _discard_late_staging!(sim::Simulation, roster::Vector{RosterEntry})
    run = sim.run
    run.feed === nothing && return nothing
    for entry in roster
        handle = _handle(entry)
        _discard_late_batch!(handle.writer, handle.diag_cell, run)
    end
    _discard_late_batch!(sim.data_plane.harness, sim.data_plane.harness_diag, run)
    nothing
end

# Design: §9.8, §10.3, §11.2, §11.8, §12.3, D-193, D-230, D-317, D-540.
# The counter increments under its lock after the store of `latest`, so a waiter
# that sees the new count finds at least this boundary there.
"""Publish the settled boundary into a pooled snapshot, enter it in the log and wake the waiters."""
function publish!(sim::Simulation, roster::Vector{RosterEntry},
                  pacer::Union{Nothing,Pacer} = nothing)
    plane, control, run = sim.data_plane, sim.control, sim.run
    snapshot = plane.pool[plane.next_pooled]
    snapshot.t, snapshot.frame, snapshot.boundary = sim.model.exec.clock.t, run.frame, run.boundary
    snapshot.counter = control.counter + 1  # the loop is the counter's only writer, so no lock
    capture_table!(snapshot.table, sim.model.exec.table)
    snapshot.status = FrameworkStatus(_status!(snapshot.status.writers, sim, roster),
                                      PacerStatus(pacer))
    run.boundary += 1
    _install!(plane, snapshot)
    log!(run.log, snapshot)
    lock(control.wake)
    try
        control.counter += 1
        notify(control.wake)
    finally
        unlock(control.wake)
    end
    nothing
end

# Design: §11.8.
# The status takes the pending vector and the account re-arms the shared empty,
# so the taken vector is never written again.
function _writer_status(who::String, account::WriterAccount, heartbeat, task_state)
    status = WriterStatus(who, account.recent, account.suppressed, account.totals, heartbeat,
                          task_state)
    account.recent = EMPTY_RECENT
    account.suppressed = KindCounts()
    status
end

# Design: §10.7, §11.2, §11.8, §12.2, D-540.
# The sticky status, not the lifecycle, tells a device with no task inside a
# run from one outside it, since `step!` holds `:running` with no task.
# `statuses` keeps the length the door gave it (see `_fill_pool!`).
"""Write `statuses`, a pooled snapshot's own, one record per writer in the drain's order, and return it."""
function _status!(statuses::Vector{WriterStatus}, sim::Simulation, roster::Vector{RosterEntry})
    plane, control = sim.data_plane, sim.control
    no_task_state = (@atomic control.stopped) ? :none : :done
    for (i, entry) in enumerate(roster)
        task = get(plane.run_tasks, entry.id, nothing)
        statuses[i] = _writer_status(_who(entry), entry.account, _heartbeat(_handle(entry).diag_cell),
                                     task === nothing ? no_task_state : _task_state(task))
    end
    statuses[end-1] = _writer_status("harness", plane.harness_account, nothing, nothing)
    statuses[end] = _writer_status("loop", sim.data_plane.loop_account, nothing, nothing)
    statuses
end

# Design: §11.2, §12.6, D-532, D-540, D-541.
# Under its own lock, since two takes on the one hazard slot would let the loop
# rewrite what the first is copying. The loop never takes the lock. The
# safepoint, outside it, lets a collection past a script that polls.
"""
    latest(sim::Simulation) -> Snapshot or nothing

Return a copy of the most recently published [snapshot](@ref g-snapshot), or
`nothing` before anything is published.

Nothing writes the copy again, so a reader on any task may hold it for as long
as it likes. Calls between two publications return the same copy. A call that
finds a new [boundary](@ref g-boundary) copies the
[signal table](@ref g-signal-table) on the caller's task, so a reader that
polls a running simulation at a high rate reads through a
[device](@ref g-device)'s handle instead. Read a [signal](@ref g-signal) off
the snapshot with `signal(snapshot, path, name)`, one of the methods of
[`signal`](@ref), and evaluate a [selector](@ref g-selector) or a
[read set](@ref g-read-set) on it with [`gather`](@ref).

`latest` serves a running simulation, from any task. Each call is a point where
Julia's garbage collector may run, as each call of [`lifecycle`](@ref) is, so a
script may poll it in a loop. While the simulation runs,
`signal`, `state`, `gather` and `modes` on the simulation itself are refused as
`ServiceLifecycle`, since the loop owns its table and its stores.
"""
function latest(sim::Simulation)
    GC.safepoint()
    plane = sim.data_plane
    hazard = plane.sim_hazard
    @lock plane.inspection begin
        pooled = _hold!(hazard, plane.published)
        pooled === nothing && return nothing
        kept = plane.inspected
        if kept === nothing || kept.counter != pooled.counter
            kept = plane.inspected = copy(pooled)
        end
        @atomic :release hazard.held = nothing
        kept
    end
end

# Design: §11.2, §13.5, D-540.
# The loop is the pool's one writer and reads between its own writes, so it
# reads in place, with no take.
"""The pooled snapshot `latest` holds, for code on the loop's task."""
_published(sim::Simulation) = @atomic :acquire sim.data_plane.published.latest

# Design: §11.2, Appendix B, D-407, D-474.
"""
    Series

The [log](@ref g-log) gathered into columns, with the retained
[boundaries](@ref g-boundary)' stamps and one typed vector per labeled read.

[`series`](@ref) returns it, gathered over the log's retained boundaries,
oldest first. A series holds these fields. Each vector in it, every
column included, has one entry per retained boundary.

- `t`: the boundaries' times.
- `frame`: their [frame](@ref g-frame) indices.
- `boundary`: their boundary ordinals.
- `columns`: a `NamedTuple` keyed as the [read set](@ref g-read-set) labels its
  entries, each column a plain vector of the entry's leaf type.

Each column also reads as a property under its label, the same vector
`columns` holds under it. `propertynames` lists the four fields first, then
the labels.

A series is called at a time, as in `flight(60.0).h`, and returns a `NamedTuple`
of the labeled values that held then, those of the last retained boundary at or
before that time. Where two boundaries share a time, as at a
[localized](@ref g-localized) event, it returns the later one's, after the
event. A time outside the series is refused as `ArgumentInvalid`. Two series are
equal where their four fields are.
"""
struct Series{NT<:NamedTuple}
    t::Vector{Float64}
    frame::Vector{Int}
    boundary::Vector{Int}
    columns::NT
end

"""The four fields of `Series`, which `series` refuses as labels."""
const _SERIES_FIELDS = (:t, :frame, :boundary, :columns)

# Design: D-474.
function Base.getproperty(x::Series, name::Symbol)
    name in _SERIES_FIELDS && return getfield(x, name)
    getfield(getfield(x, :columns), name)
end
Base.propertynames(x::Series) = (_SERIES_FIELDS..., keys(getfield(x, :columns))...)

Base.:(==)(a::Series, b::Series) =
    a.t == b.t && a.frame == b.frame && a.boundary == b.boundary && a.columns == b.columns
Base.isequal(a::Series, b::Series) =
    isequal(a.t, b.t) && isequal(a.frame, b.frame) && isequal(a.boundary, b.boundary) &&
    isequal(a.columns, b.columns)
Base.hash(x::Series, seed::UInt) = hash(x.columns, hash(x.boundary, hash(x.frame, hash(x.t, seed))))

# Rounded to `Float64` first, as the stamps are the floats nearest their exact
# instants, so `1//10` finds the frame top at 0.1.
function (log_series::Series)(t::Real)
    stamps, instant = log_series.t, Float64(t)
    span = isempty(stamps) ? nothing : (first(stamps), last(stamps))
    span !== nothing && first(span) ≤ instant ≤ last(span) || throw(DiagnosticError(ArgumentInvalid(
        call = :Series, reason = :range, argument = :t, value = t, related = span)))
    row = searchsortedlast(stamps, instant)
    map(column -> column[row], log_series.columns)
end

# Design: §11.2, §11.3, §14.4, D-406, D-407, D-474.
# The labels never reach a compiled body, so a new label set costs no
# compilation, and only a new leaf type or chain does.
"""
    series(sim::Simulation, read_set::Reads) -> Series

Gather the signals of the [log](@ref g-log)'s retained
[boundaries](@ref g-boundary) into one typed column per entry of a
[read set](@ref g-read-set).

The read set comes from [`reads`](@ref), or [mounted](@ref g-mounting) under a
prefix with [`at`](@ref). It resolves against the build, and each entry is
gathered over the retained boundaries, oldest first, into a plain vector of the
entry's type. The returned [`Series`](@ref) holds the boundaries' `t`, `frame`
and `boundary` beside `columns`, a `NamedTuple` keyed as the read set labels its
entries. Before anything is published the columns are empty, typed all the same.

`series` is refused as `ServiceLifecycle` while `running`, and as
`ArgumentInvalid` with the reason `:disabled` under the opening call's
`log_signals = false`. Under a read set given to `log_signals`, the log keeps
the whole cell of each of its entries, and `series` answers any read whose cell
it keeps, at any leaf and under any label. Every other read is refused as
`ReadResolution` with the reason `:not_logged`, collected into one throw. A
bare `NamedTuple` of [selectors](@ref g-selector) or a whole
[tap set](@ref g-taps) in place of a read set is refused as `ReadSetMisuse`,
and so is a read labeled `t`, `frame`, `boundary` or `columns`, the names of
the series' own fields. A selector or mount whose path names no
[component](@ref g-component) is refused as `PathResolution`, and any other
selector that does not resolve as `ReadResolution`.
"""
function series(sim::Simulation, read_set::Reads)
    # a label the series' fields already take could not read as a property
    # (D-474); refused before the lifecycle, as the bare NamedTuple is
    for label in read_set.labels
        label in _SERIES_FIELDS && throw(DiagnosticError(ReadSetMisuse(
            observed = ReadSelector, reason = :reserved_label, label = label)))
    end
    assert_stopped(sim, :series)
    run_log = sim.run.log
    run_log.signals || throw(DiagnosticError(ArgumentInvalid(call = :series, reason = :disabled)))
    reader = _compile_reads(read_set, sim.model.deployment.build, Float64; source = :table)
    entries = _logged_entries(run_log, read_set, reader.entries)
    slots = _retained_slots(run_log)
    stamps = LogStamp[_stamp_at(run_log, slot) for slot in slots]
    columns = Any[_column(run_log, slots, entry) for entry in entries]
    Series([stamp.t for stamp in stamps], [stamp.frame for stamp in stamps],
           [stamp.boundary for stamp in stamps], _labeled_values(read_set.labels, columns))
end

# Design: §11.2, §14.4.
"""
The entries at their addresses in the log's table, or a `DiagnosticError` of one
`ReadResolution` `:not_logged` per read whose cell the log does not keep.
"""
function _logged_entries(run_log::RunLog, read_set::Reads, entries::Vector{Any})
    diags = Diagnostic[]
    logged_entries = Any[]
    mount = foldl(_join, read_set.prefixes; init = "")
    for (label, selector, entry) in zip(read_set.labels, read_set.selectors, entries)
        addr = _logged_addr(entry.addr, run_log.ranges)
        if addr === nothing
            push!(diags, ReadResolution(label = label, selector = _spell(selector),
                                        mount = mount, reason = :not_logged,
                                        candidates = run_log.labels))
        else
            push!(logged_entries, CellRead(addr))
        end
    end
    isempty(diags) || throw(DiagnosticError(diags))
    logged_entries
end

# Design: §14.2, D-488.
series(::Simulation, other) = _not_a_read_set(other)

# One column, the function barrier: specialized on the entry's location alone,
# the eltype read off it so an empty log yields a typed empty vector. The
# column views die here, so a series holds none of the log's storage.
function _column(run_log::RunLog, slots::Vector{Int}, entry::CellRead)
    column = Vector{_port_type(entry.addr)}(undef, length(slots))
    for (i, slot) in enumerate(slots)
        page, slot_column = _page_column(run_log, slot)
        column[i] = _read(entry, _slot_table(run_log.pages[page], slot_column))
    end
    column
end

# Design: §11.2, §11.8.
"""
    StatusSeries

The [log](@ref g-log)'s [framework status](@ref g-framework-status), one record
per retained [boundary](@ref g-boundary), beside the boundaries' stamps.

[`status_series`](@ref) returns it, oldest first. A status series holds these
fields, each a vector with one entry per retained boundary.

- `t`, `frame`, `boundary`: the stamps, as in a [`Series`](@ref).
- `status`: the `FrameworkStatus` published at the boundary, with one
  [`WriterStatus`](@ref) per writer in `status.writers` and the pacer's record
  in `status.pacer`.
"""
struct StatusSeries
    t::Vector{Float64}
    frame::Vector{Int}
    boundary::Vector{Int}
    status::Vector{FrameworkStatus}
end

# Design: §11.2, §11.3, §11.8.
"""
    status_series(sim::Simulation) -> StatusSeries

Return the [framework status](@ref g-framework-status) of each of the
[log](@ref g-log)'s retained [boundaries](@ref g-boundary), oldest first.

The returned [`StatusSeries`](@ref) holds the stamps that [`series`](@ref)
returns, beside one status per boundary. The last is the status of the latest
published boundary, so its `totals` are the run's final counters. Before
anything is published the vectors are empty.

`status_series` is refused as `ServiceLifecycle` while `running`, as `series`
is, and as `ArgumentInvalid` with the reason `:disabled` under the opening
call's `log_status = false`.
"""
function status_series(sim::Simulation)
    assert_stopped(sim, :status_series)
    run_log = sim.run.log
    run_log.status ||
        throw(DiagnosticError(ArgumentInvalid(call = :status_series, reason = :disabled)))
    slots = _retained_slots(run_log)
    stamps = LogStamp[_stamp_at(run_log, slot) for slot in slots]
    StatusSeries([stamp.t for stamp in stamps], [stamp.frame for stamp in stamps],
                 [stamp.boundary for stamp in stamps],
                 FrameworkStatus[_status_at(run_log, slot) for slot in slots])
end

# Design: §11.5, §12.6, §12.7, §13.4, D-029, D-038, D-261, D-274, D-543.
"""
    trace(sim::Simulation) -> Trace

Return the current run's input [trace](@ref g-trace) as a new value, the one
[`replay!`](@ref) takes.

The returned [`Trace`](@ref) holds the [checkpoint](@ref g-checkpoint) the run
opened from and every [batch](@ref g-batch) the loop applied since. The state
trajectory, the [log](@ref g-log) included, is derived from it, never the
reverse. The value is detached from the run, so later [frames](@ref g-frame)
never reach it.

The run keeps its trace in a compact form of its own. Each call builds a new
`Trace` from it and allocates every record anew, so its cost follows the run's
length.

`trace` is refused as `ServiceLifecycle` while `running`, as [`series`](@ref)
is, and as `MissingInit` while the simulation is `built`. A simulation is
`built` before [`init!`](@ref) or another call that opens a run, and after an
`init!` whose [boundary zero](@ref g-boundary-zero) threw. Under the opening
call's `trace = false` it is refused as `ArgumentInvalid`.
"""
function trace(sim::Simulation)
    assert_stopped(sim, :trace)
    lifecycle_state = lifecycle(sim)
    trc = sim.run.trace
    lifecycle_state === :built &&
        throw(DiagnosticError(MissingInit(op = :trace, status = lifecycle_state)))
    trc === nothing &&        # §11.5's kill switch, which rides on the run's trace (D-260)
        throw(DiagnosticError(ArgumentInvalid(call = :trace, reason = :disabled)))
    Trace(_detach(trc.header), copy(trc.schemas),
          _decoded_batches(trc, sim.model.exec.act.layout), trc.frames)
end

# The table's reads on the simulation, each forwarded to its model (model.jl, D-317).

# Design: §7.3, §11.3, §14.4, Appendix B, D-317, D-440, D-488.
signal(sim::Simulation, path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    (assert_stopped(sim, :signal); signal(sim.model, path, leaf))
state(sim::Simulation, path::AbstractString) = (assert_stopped(sim, :state); state(sim.model, path))
gather(sim::Simulation, @nospecialize(read)) = (assert_stopped(sim, :gather); gather(sim.model, read))
modes(sim::Simulation, path::AbstractString) = (assert_stopped(sim, :modes); modes(sim.model, path))
