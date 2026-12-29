# The simulation that drives a `Model{Float64}` (§9.1, §9.2, §12.6): its
# doors, its run bracket and step loop, the roster, and the data plane's
# staging, drain and publication. The stepper seam (§10.2) and the phase-body
# accessor (§9.7) are model.jl's.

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
- `residue`: a [`WriterStatus`](@ref) for each writer that reported a diagnostic
  after the final snapshot, collected as the run ended, logged and never
  published.
"""
struct TerminationRecord
    t::Float64
    policy::StopPolicy
    source::TerminationSource
    residue::Vector{WriterStatus}
end

# Design: §11.5, §12.6, Appendix B, D-218, D-255, D-260, D-261, D-317, D-527,
# D-543, D-579, D-584.
"""
    Run

The state of one run, with its [log](@ref g-log), its [trace](@ref g-trace), its
outcome, its [boundary](@ref g-boundary) count and whether it opened.

A simulation's current run is `sim.run`, and [`closed`](@ref) takes it.
[`init!`](@ref), [`overlay!`](@ref), [`restore!`](@ref) and [`replay!`](@ref)
each replace it with a fresh one, and nothing else does. A simulation starts
with an empty run, so every read finds one.

A run is unopened until the call that built it completes, as its last write. It
is open from then until its [termination record](@ref g-termination-record) is
written, and closed after. A call that throws after replacing the run leaves it
unopened, and [`lifecycle`](@ref) reads `:built`.

The run's contents are read through the simulation. [`series`](@ref) and
[`status_series`](@ref) read the log. [`trace`](@ref) builds a [`Trace`](@ref)
from the trace. [`termination`](@ref) returns the record of how the run ended.
[`mode`](@ref) says whether a recording is attached. `land_at` holds the
instants no [step](@ref g-step) crosses, given to the call that opened the run.
[`checkpoint`](@ref) returns them, the boundary ordinal and the time of the last
[drain](@ref g-drain) beside the model's state.
"""
mutable struct Run
    const log::RunLog                             # §11.2's retained boundaries
    const trace::Union{Nothing,RunTrace}          # §11.5's recording, `nothing` under the switch
    const land_at::Vector{Float64}                # the instants no step crosses, sorted
    feed::Union{Nothing,ReplayFeed}               # the attached recording: the mode's one source
    termination::Union{Nothing,TerminationRecord}   # the tail's one write (§13.5)
    boundary::Int    # the published-boundary ordinal (§12.3, D-230); boundary zero = 0
    last_drain::Union{Nothing,Float64}   # the last one the state has seen, in this run or before it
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
            push!(diags, _out_of_range(:Simulation, :join_timeout, join_timeout,
                "`join_timeout` must be a positive real — the shutdown tail's join cap in " *
                "seconds of wall clock, got", "§12.4"))
        (@atomic :acquire model.consistent) &&
            push!(diags, ArgumentInvalid(call = :Simulation, reason = :consistent,
                argument = :model, text =
                "`Simulation` was given a consistent model, whose settled state the first " *
                "door would overwrite unseen — take the state in with `restore!(sim, " *
                "checkpoint(model))`, or call `Simulation(deployment)` (§9.2, D-527)"))
        (@atomic :acquire model.claimed) && push!(diags, _claimed(:Simulation))
        refuse_any(diags)
        (@atomicreplace model.claimed false => true).success || refuse(_claimed(:Simulation))
        table = model.executor.table
        run = Run(RunLog(true, true, _whole_ranges(table.blocks), Symbol[], String[], 1, typemax(Int), table),
                  nothing, Float64[], nothing, nothing, 0, nothing, false)
        ST = typeof(table)
        new{M,ST}(model, DataPlane{ST}(model.executor),
                  Control(Float64(join_timeout)), run)
    end
end

# Design: §9.1, §9.2, §9.4, §12.4, §12.6, §13.5, Appendix B, Appendix C, D-198,
# D-229, D-255, D-256, D-260, D-261, D-317, D-318, D-527.
"""
    Simulation(model::Model{Float64}; join_timeout = 5.0) -> Simulation
    Simulation(deployment::Deployment; join_timeout = 5.0,
               chunk_size = 16) -> Simulation
    Simulation(build::Build; h_max, Δt_base = nothing, h_min = nothing,
               h_max_start = nothing, algorithm = RK4(), firing_budget = 4,
               localization_reltol = nothing, localization_abstol = nothing,
               localization_budget = 8, attempt_budget = 7, join_timeout = 5.0,
               chunk_size = 16) -> Simulation
    Simulation(root::AbstractComponent; h_max, Δt_base = nothing,
               h_min = nothing, h_max_start = nothing, algorithm = RK4(),
               firing_budget = 4, localization_reltol = nothing,
               localization_abstol = nothing, localization_budget = 8,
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
[`h_max`](@ref g-h_max) is required, as for [`Deployment`](@ref).

`join_timeout` is a positive real, refused as `ArgumentInvalid` otherwise. It
never changes the trajectory.

The [stop policy](@ref g-stop-policy) and the recording are not configured here.
`t_end` and `ignore_stop_requests` are keywords of each advance, [`run!`](@ref)
and [`step!`](@ref). `land_at`, `trace`, `log_signals`, `log_status`,
`log_every` and `log_max` are keywords of the calls that open a run, [`init!`](@ref),
[`overlay!`](@ref), [`restore!`](@ref) and [`replay!`](@ref).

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

# Design: §13.5, D-255, D-256, D-572.
"""`t_end` as a `Float64`, or a thrown `ArgumentInvalid` that names `call`."""
_t_bound(sim::Simulation, t_end, call::Symbol) =
    (t_end isa Real && t_end ≥ 0) ? Float64(t_end) :
    refuse(_out_of_range(call, :t_end, t_end,
        "`t_end` must be a real ≥ 0 — the time the run ends at, Inf the unbounded default — got", "§13.5"))

# Design: §12.1, D-269.
"""`p` as a `Float64`, or a thrown `ArgumentInvalid` that names `call`."""
_pace_value(p, call::Symbol) = (p isa Real && Float64(p) > 0) ? Float64(p) :
    refuse(_out_of_range(call, :pace, p,
        "`pace` must be a positive real — simulated seconds per wall-clock second, " *
        "Inf the pacer-off default — got", "§10.7, §12.1"))
"""`value` as a `Float64`, or a thrown `ArgumentInvalid` that names `call`."""
_margin_value(value, call::Symbol) = (value isa Real && value ≥ 0) ? Float64(value) :
    refuse(_out_of_range(call, :margin, value,
        "`margin` must be a real ≥ 0 — the wait's spin share in seconds, 0 pure " *
        "sleep and Inf pure spin — got", "§10.7, §12.1"))

# Design: §10.7, D-573.
"""`lead` as a `Float64`, or a thrown `ArgumentInvalid`."""
_lead_value(lead) = (lead isa Real && lead ≥ 0 && isfinite(Float64(lead))) ? Float64(lead) :
    refuse(_out_of_range(:run!, :lead, lead,
        "`lead` must be a finite real ≥ 0 — the seconds of schedule a paced run computes " *
        "between two waits, 0 a wait at every step — got", "§10.7"))

# Design: §10.5, §12.6, §13.1, D-229, D-579.
"""
The instants of a door's `land_at`, a finite real or an iterable of them, sorted and
without repeats, or a thrown `ArgumentInvalid` that names `call`.
"""
Base.@nospecializeinfer function _land_at_instants(call::Symbol, @nospecialize(land_at))
    # (see `_as_type`)
    given = land_at isa Real ? Any[land_at] :
            applicable(iterate, land_at) ? invokelatest(append!, Any[], land_at)::Vector{Any} : nothing
    instants = Float64[]
    if given !== nothing && all(instant -> instant isa Real, given)
        for instant in given
            push!(instants, invokelatest(Float64, instant)::Float64)
        end
    end
    given !== nothing && length(instants) == length(given) && all(isfinite, instants) ||
        refuse(_out_of_range(call, :land_at, land_at,
            "`land_at` must be a finite real or an iterable of them — the instants no step " *
            "crosses — got", "§10.5"))
    unique!(sort!(instants))
end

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
# the pass, whose vectors a script that takes one step at a time pays each step.
"""The collecting method's paths, or a thrown `DiagnosticError` of every refusal."""
function _ignored_requests(layout::Layout, ignore_stop_requests; site::Symbol)
    ignore_stop_requests === :all || !(ignore_stop_requests isa Union{Symbol,AbstractString}) ||
        refuse(_out_of_range(site, :ignore_stop_requests, ignore_stop_requests,
            "`ignore_stop_requests` must be `:all` or an iterable of requester paths — " *
            "a bare string or another symbol is neither — got", "§13.5"))
    ignore_stop_requests === () && return NONE_IGNORED
    diags = Diagnostic[]
    r = _ignored_requests(layout, ignore_stop_requests, diags; site)
    refuse_any(diags)
    r
end

# Design: §13.5, D-255, D-260, D-261, D-316, D-547.
# The bound throws before the paths are read, so a call with a bad bound and a
# bad path is refused for the bound.
"""The advance's `StopPolicy`, or a thrown `DiagnosticError`."""
function _bind_policy(sim::Simulation, t_end, ignore_stop_requests, site::Symbol)
    bound = _t_bound(sim, t_end, site)
    StopPolicy(bound, _ignored_requests(sim.model.executor.act.layout, ignore_stop_requests; site))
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
- `:running`: [`run!`](@ref) or `step!` holds the loop.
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

# Design: §12.6, §12.7, D-218, D-260, D-561.
"""
    mode(sim::Simulation) -> Symbol

Return the [input mode](@ref g-input-mode), `:live` or `:replay`.

Under `:live` the model's inputs come from the
[staging cells](@ref g-staging-cell), which [`stage!`](@ref) and the
[devices](@ref g-device) write. Under `:replay` they come from the recording
that [`replay!`](@ref) attached. The mode is independent of the
[`lifecycle`](@ref) state, which says whether the simulation may advance at all.

While the mode is `:replay`, the recording bounds every advance. An advance
halts once it reaches the recording's end, and the mode then returns to `:live`.
Under an adaptive method a [replay](@ref g-replay) can pass that end by part of a
[step](@ref g-step), as [`replay!`](@ref) says.

Every call that opens a run sets the mode. [`init!`](@ref), [`overlay!`](@ref)
and [`restore!`](@ref) set `:live`, and `replay!` sets `:replay`.
[`live!`](@ref) changes it alone, and only while the simulation may advance. In
a terminal state the mode does not matter, since nothing advances. Only a
`stopped` simulation advances again, once a call opens a new run.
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
        residue::Vector{WriterStatus}) =
    TerminationRecord(_published(sim).t, StopPolicy(policy.t_end, copy(policy.ignored)), source,
                      residue)

# Design: §13.5, D-261, D-316, D-547.
# The requester roster is index-aligned with the `StopFlag` block.
"""The first honoured requester holding in the latest snapshot, or `nothing`."""
function _stop_hit(sim::Simulation, ignored::Vector{String})
    requesters = sim.model.executor.act.layout.requesters
    isempty(requesters) && return nothing
    snapshot = _published(sim)
    flags = getfield(snapshot.table.blocks, STOP_FLAG_KEY)
    for (i, requester) in enumerate(requesters)
        flags[i] === STOP_REQUESTED && !(requester.path in ignored) && return requester
    end
    nothing
end

# Design: §11.3, §12.6, §13.6, D-232, D-317, D-522, D-561.
"""Throw `ServiceLifecycle` unless `sim`'s state is in `legal`, one of diagnostics.jl's lists."""
function _assert_lifecycle(sim::Simulation, op::Symbol, legal::Tuple{Vararg{Symbol}})
    state_label = lifecycle(sim)
    state_label in legal || refuse(ServiceLifecycle(op = op, status = state_label,
                                                    legal = collect(legal)))
    nothing
end

# Forwarded to the model (model.jl, D-317).
phase_bodies(sim::Simulation) = phase_bodies(sim.model)

# Design: §9.1, §11.2, D-229, D-261, D-530.
"""A door's recording keywords, checked, with the cells a `log_signals` read set keeps."""
struct Recording{R<:NamedTuple}
    trace::Bool
    log_signals::Bool
    log_status::Bool
    ranges::R                  # as `RunLog`'s
    labels::Vector{Symbol}
    log_every::Int
    log_max::Int               # `typemax(Int)` for `Inf`
end

# Design: §9.1, §11.2, D-229, D-261, D-529.
# Each door calls it after its lifecycle gate and before its first write. It does
# not compile for a read set's type, so a new selection costs little.
"""
The `Recording` of the keywords `call` was given, or one thrown `DiagnosticError` of every
keyword out of range and every unresolved read of a `log_signals` read set.
"""
Base.@nospecializeinfer function _recording(sim::Simulation, call::Symbol, trace_switch,
                                            @nospecialize(log_signals), log_status,
                                            log_every, log_max)
    diags = Diagnostic[]
    invalid(argument, value, head) =
        push!(diags, _out_of_range(call, argument, value, "`$argument` must be $head, got", "§11.2"))
    # The two whose texts end otherwise: one cites no section, one another.
    trace_switch isa Bool || push!(diags, ArgumentInvalid(call = call, reason = :range,
        argument = :trace, value = trace_switch, text =
        "`trace` must be true or false — §11.5's trace kill switch, got $(repr(trace_switch))"))
    blocks = sim.model.executor.table.blocks
    ranges, labels = _whole_ranges(blocks), Symbol[]
    if log_signals isa Reads
        reader, refusals = _resolve_reads(log_signals, sim.model.deployment.build, Float64;
                                          source = :table)
        append!(diags, refusals)
        isempty(refusals) &&
            (ranges = _selected_ranges(sim.model.executor.act.layout, blocks, reader.entries))
        labels = log_signals.labels
    else
        log_signals isa Bool || invalid(:log_signals, log_signals,
            "true, false or a read set from `reads` — the cells the log keeps")
    end
    log_status isa Bool || invalid(:log_status, log_status,
        "true or false — whether the log keeps the framework status")
    _is_count(log_every) ||
        invalid(:log_every, log_every, "an integer ≥ 1 within `Int`")
    _is_count(log_max) || log_max === Inf ||
        invalid(:log_max, log_max, "an integer ≥ 1 within `Int`, or Inf as the explicit opt-out")
    refuse_any(diags)
    Recording(trace_switch, log_signals !== false, log_status, ranges, labels, Int(log_every),
              log_max === Inf ? typemax(Int) : Int(log_max))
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
        for (k, L) in enumerate(leaf_eltypes(P)), j in 1:count(==(L), cell_types(P))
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
            offset, n_cells = cell.offsets[k]::Int, count(==(L), cell_types(P))::Int
            push!(wanted[_cell_key(L)], offset+1:offset+n_cells)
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
@noinline function _mapped_log(table::SignalTable, recording::Recording, names::Vector{String})
    run_log = RunLog(recording.log_signals, recording.log_status, recording.ranges,
                     recording.labels, names, recording.log_every, recording.log_max, table)
    (run_log.signals || run_log.status) && _add_page!(run_log, table)
    run_log
end

# Design: §9.8, §11.2, D-137, D-530.
"""
Reserve the log of the run a door opens, or throw `ArgumentInvalid` with the
reason `:reservation` when the system refuses it.
"""
function _reserve_log(sim::Simulation, call::Symbol, recording::Recording)
    try
        _mapped_log(sim.model.executor.table, recording,
                    String[writer.who for writer in sim.data_plane.writers])
    catch err
        err isa SystemError || err isa OverflowError || err isa OutOfMemoryError || rethrow()
        err isa OverflowError || GC.gc()         # frees what the refused log had mapped
        _refuse_log(call, recording.log_max == typemax(Int) ? Inf : recording.log_max)
    end
end

@noinline _refuse_log(call::Symbol, @nospecialize(log_max)) =
    refuse(ArgumentInvalid(call = call, reason = :reservation, argument = :log_max,
        value = log_max, text =
        "`$call` could not reserve its log's storage at `log_max = $(repr(log_max))`: " *
        "the system refused the mapping or its size overflows `Int` — pass a smaller " *
        "`log_max` or a read set to `log_signals`, or switch a part off with " *
        "`log_signals = false` or `log_status = false`. The previous " *
        "run is intact, and its log, still held until a door succeeds, counts where " *
        "the system adds reservations together (§11.2, §9.8)"))

# Design: §9.8, §11.5, §12.6, D-543.
"""
Reserve the trace of the run a door opens, `nothing` under `trace = false`, or throw
`ArgumentInvalid` with the reason `:reservation` when the system refuses its first page.
"""
function _reserve_trace(sim::Simulation, call::Symbol, recording::Recording,
                        inherited::Vector{Pair{String,Vector{Symbol}}})
    recording.trace || return nothing
    try
        RunTrace(sim.model.executor.act.layout, vcat(inherited, _writer_schemas(sim.data_plane)), length(inherited))
    catch err
        err isa SystemError || err isa OutOfMemoryError || rethrow()
        _refuse_trace(call)
    end
end

@noinline _refuse_trace(call::Symbol) =
    refuse(ArgumentInvalid(call = call, reason = :reservation, argument = :trace, value = true, text =
        "`$call` could not reserve its trace's first page: the system refused the mapping — " *
        "switch the trace off with `trace = false`, or leave it room with a smaller `log_max`, " *
        "whose storage `$call` reserves first. The previous run is intact, and its log and its " *
        "trace, still held until a door succeeds, count where the system adds reservations " *
        "together (§11.5, §9.8)"))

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
    reserved > total ÷ 2 && report_cell!(_loop_writer(plane).diag, LogMemory(reserved, Int(total)))
    nothing
end

"""The writer schemas of a run that replays no recording."""
const NO_SCHEMAS = Pair{String,Vector{Symbol}}[]

# Design: §9.8, §11.2, §11.4, §11.5, §11.8, §12.6, §12.7, D-255, D-260, D-261,
# D-274, D-317, D-429, D-524, D-527, D-530, D-540, D-543, D-556, D-579, D-584.
# A refused reservation leaves the old run installed with its log, and the trace's
# comes second, so a refused log leaves no page mapped for its collection to miss.
# `settle` is unspecialized, so the doors share one compile. The roster's lock
# holds off a roster change until the run reads as open (see `attach!`).
"""
Install the run the door `op` opens at `boundary`, then call `settle` with its hooks to write
the model and publish, `inherited` and `feed` an attached recording's schemas and records.
"""
function _open!(@nospecialize(settle), sim::Simulation, op::Symbol, recording::Recording,
                boundary::Int, land_at::Vector{Float64}, last_drain::Union{Nothing,Float64},
                inherited = NO_SCHEMAS, feed = nothing)
    plane, table = sim.data_plane, sim.model.executor.table
    _compile_chunks!(sim.model.executor)
    _compile_chunks!(sim.model.stepper)
    @lock plane.claimedby.lock begin
        run_log = _reserve_log(sim, op, recording)
        run_trace = _reserve_trace(sim, op, recording, inherited)
        # the first write, so a throw past it leaves an unopened run
        sim.run = Run(run_log, run_trace, land_at, feed, nothing, boundary, last_drain, false)
        _fill_pool!(plane, table, sim.model.deployment.build)
        _collect_dropped_logs(Sys.total_memory())
        _take!(_loop_writer(plane).diag)     # a replaced log's advisory, which no step drained
        _report_log_memory!(plane, run_log, Sys.total_memory())
        foreach(_reset!, plane.writers)
        @atomic sim.control.stop_source = nothing
        settle(LoopHooks(sim, nothing, NONE_IGNORED))
        # taken after the settling, so a throw inside it leaves no header
        run_trace === nothing || (run_trace.header = _checkpoint(sim))
        @atomic :release sim.run.opened = true   # the last write
    end
    nothing
end

# Design: §6.3, §10.5, §10.6, §11.2, §11.4, §11.5, §11.8, §12.6, §12.7, §13.4,
# §13.5, §13.6, §14.1, §14.3, §14.5, §14.6, Appendix B, D-029, D-038, D-063,
# D-205, D-218, D-223, D-255, D-260, D-261, D-274, D-317, D-457, D-527, D-543,
# D-579.
"""
    init!(sim::Simulation, condition = set(); t0 = 0, land_at = (),
          trace = true, log_signals = true, log_status = true, log_every = 1,
          log_max = 65536) -> Nothing

Initialize the simulation from a [condition](@ref g-condition) on the declared
defaults, and run [boundary zero](@ref g-boundary-zero) at `t0`.

`init!` resets the state to the declared defaults, applies the condition's
overrides, sets the clock to `t0` and runs boundary zero. The condition is
addressed by [component](@ref g-component) path and built with [`set`](@ref) and
its combinators. [Root inputs](@ref g-root-input) have no declared default, so
the condition must give every one of them a value.

`t0` is held exact, so `-3//10` is the decimal and `-0.3` the float nearest it.
It is refused as `ArgumentInvalid` if not finite, if `Rational{Int}` cannot hold
it exactly, as for `1e-4`, or if the clock's exact integers cannot count to the
first [due instant](@ref g-due-instant) from it.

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
[`run!`](@ref), and the batch waits for the first [step](@ref g-step).

The [diagnostic cells](@ref g-diagnostic-cell) of the [devices](@ref g-device)
and of the [harness writer](@ref g-harness-writer) are not cleared. A rejection
recorded while stopped therefore still reaches the
[framework status](@ref g-framework-status) of the [snapshot](@ref g-snapshot)
of the next run's first step.

`init!` is the only call that runs boundary zero, and a completed boundary zero
is what [`run!`](@ref) and [`step!`](@ref) need. [`restore!`](@ref) and
[`replay!`](@ref) are the alternatives, which start from a checkpoint in the
condition's place. To start again from a saved state, call
[`checkpoint`](@ref), then `restore!`, then `run!`.

Time is a keyword, never a condition [entry](@ref g-entry).

`land_at` gives instants that no step of the run crosses. A step that would end
past one is cut there. A [boundary](@ref g-boundary) publishes at the instant,
and the next step starts from it. No step before the first one cut moves. A
fixed-step method then takes the rest of the step it cut. Under an adaptive
method the cut step can take the place of several shorter ones. Where the method
rejects the cut length, several steps can lead to the instant instead. A set such
as `0:1:120` lets two runs under an adaptive method be compared at common times,
where their steps differ. The instants belong to the run, so a
[`checkpoint`](@ref) and the trace carry them, and `replay!` lands on them again.
One at or before `t0` has no effect.

An instant within 4 ulps of a step's end adds no step, so `k * 0.1` meets a
[tick](@ref g-tick) at `k//10`. A sum such as `t += 0.1` drifts further, and each
of its instants then costs a short step beside the tick. Give a range, as in
`0:0.1:120`.

Turn `trace` off only to save memory in a long session, since an untraced
session can never be reproduced. The trace keeps its batches in pages, the first
reserved here and the others as it fills. A page the system refuses ends the
run `errored`, and [`trace`](@ref) still returns what the run recorded.

The log keeps the run's first and latest boundaries, and at `log_max` it thins
its middle by doubling its stride. An odd bound keeps one boundary fewer. The log
copies each boundary it keeps into storage it reserves here. Under a finite bound
it reserves up to `log_max + 2` boundaries whole, and under `log_max = Inf` a
first page, with others added as it fills. Memory is committed as a boundary is
first written. [`series`](@ref) reads the [signals](@ref g-signal) it logged and
[`status_series`](@ref) the framework status. Under `log_max = Inf`, a page the
system refuses ends the run `errored`, and both still read what the log holds.
A finite bound reserves all its storage here, so it cannot fail this way.

The five recording keywords never change the trajectory. Two runs that differ
only in them produce bitwise-identical trajectories. Each configures the run
this call opens, and the next run follows whatever its own call declares.
[`overlay!`](@ref), [`restore!`](@ref) and [`replay!`](@ref) take the same five.

`init!` is refused as `ServiceLifecycle` while the simulation is `running`, and
once it is `errored`. A recording keyword out of range is refused as
`ArgumentInvalid`, and so is a `land_at` that is neither a finite real nor an
iterable of them. A log's storage or a trace's first page that the system refuses
to reserve is refused so too, with the reason `:reservation`. A `log_signals`
read that does not resolve is refused as `PathResolution` or `ReadResolution`. A
condition that does not resolve against the build is refused as
`ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`, and a root input the condition leaves without a value as
`UninitializedInputs`. Every refusal comes before any write, so a refused
`init!` leaves the simulation exactly as it was. The reservations of the log
and of the trace's first page come last, and one the system refuses or an
interrupt cuts leaves the old run and its log as they were too.

A throw inside boundary zero, an `InterruptException` included, arrives as a
`StepError` with host `:boundary_zero`. It leaves the
simulation `built`, with no trace, and `init!`, `restore!` and `replay!` legal
again. `init!` under the same condition reproduces it, unless an interrupt cut
it. Any other throw after the refusals, an interrupt included, also leaves the
simulation `built`. The last run's log is gone by then, and [`series`](@ref) and
[`status_series`](@ref) read the new one, empty unless boundary zero published.

# Keywords

- `t0`: the start time, a `Rational{Int}`, an integer or a float at its exact
  value.
- `land_at`: the instants no step crosses, a finite real or an iterable of them.
- `trace`: record the input trace of this run.
- `log_signals`: the signals the log keeps, `true` for every
  [cell](@ref g-cell), `false` for none, or a [read set](@ref g-read-set)
  from [`reads`](@ref), whose entries' whole cells it keeps.
- `log_status`: keep the framework status of each logged boundary.
- `log_every`: keep every `log_every`-th published boundary in the log, an
  integer of at least 1.
- `log_max`: the most boundaries the log keeps between its first and latest, an
  integer of at least 1, or `Inf` for no bound.
"""
function init!(sim::Simulation, condition = set(); t0 = 0, @nospecialize(land_at = ()), trace = true,
               @nospecialize(log_signals = true), log_status = true, log_every = 1, log_max = 65536)
    _assert_lifecycle(sim, :init!, STOPPED_SIM_LEGAL)
    recording = _recording(sim, :init!, trace, log_signals, log_status, log_every, log_max)
    _origin(:init!, t0, sim.model.deployment)
    instants = _land_at_instants(:init!, land_at)
    plan = resolve_condition(condition, sim.model.deployment.build, Float64)   # both refusals precede every write
    assert_total(plan, sim.model.deployment.build.structure, :init!)
    _open!(hooks -> init!(sim.model, plan; t0, hooks), sim, :init!, recording, 0, instants,
           nothing)
end

# Design: §12.4, §12.6, §13.4, D-273, D-274, D-319, D-429, D-581, D-584.
"""
    checkpoint(sim::Simulation) -> Checkpoint

Return the simulation's state at the [boundary](@ref g-boundary) its clock rests
on, with what belongs to its run.

A [checkpoint](@ref g-checkpoint) is a [`Checkpoint`](@ref), whose docstring
lists what it holds.

[`restore!`](@ref) puts it back. To write a [condition](@ref g-condition) onto a
stopped run, use [`overlay!`](@ref).

`checkpoint` is legal while the simulation is `initialized` or `stopped`, its
[stores](@ref g-store) committed and consistent. It is refused as
`ServiceLifecycle` while `built`, `running` or `errored`. A [step](@ref g-step)
cut by a throw, an [interrupt](@ref g-operator-interrupt) included, leaves the
simulation `errored`.

A [stop request](@ref g-stop-request) can end a run at a
[localized](@ref g-localized) event time [`t*`](@ref g-t), such as a touchdown,
and `checkpoint` then reads the state there. A run restored from it opens a new
step at that time. A fixed-step method keeps its later step ends, and an
adaptive one can take other steps than a run that ignored the request.
"""
function checkpoint(sim::Simulation)
    _assert_lifecycle(sim, :checkpoint, REST_LEGAL)
    _checkpoint(sim)
end
_checkpoint(sim::Simulation) =
    Checkpoint(checkpoint(sim.model), sim.run.boundary, copy(sim.run.land_at), sim.run.last_drain)

# Design: §12.6, D-223, D-261, D-273, D-429, D-527, D-579.
"""
    overlay!(sim::Simulation, condition = set(); trace = true, log_signals = true,
             log_status = true, log_every = 1, log_max = 65536) -> Nothing

Write a [condition](@ref g-condition) onto the simulation's state at rest, and
open a fresh run from the result.

The condition overwrites the [stores](@ref g-store) it names. Every other store,
the clock and the event [priors](@ref g-prior) are kept. The
[harmonic grid](@ref g-harmonic-grid) is kept too. A partial store
[entry](@ref g-entry) merges onto the current store.
[Root-input](@ref g-root-input) entries are allowed, with no need to cover every
root input.

The overlaid state then settles. The [components](@ref g-component)'
`x_projection` hooks run and [events](@ref g-state-event) fire until none is
left to fire or the [firing budget](@ref g-firing-budget) stops them, but no
discrete output stage and no `s_update` runs. An overlaid discrete store is
therefore the state of the component's next [tick](@ref g-tick), and its held
output stays until that tick. An event the overlay moves into
[holding](@ref g-edge-semantics) fires at once, before the next integration
[step](@ref g-step).

The settling publishes one [snapshot](@ref g-snapshot) at the stopped run's `t`.
The new run's [trace header](@ref g-trace-header) is the
[checkpoint](@ref g-checkpoint) taken after it, so [`replay!`](@ref) reproduces
the overlaid trajectory with no record of the overlay. To change the inputs
rather than the state, use [`restore!`](@ref) followed by [`stage!`](@ref).

Like `restore!`, `overlay!` drops every [batch](@ref g-batch) still waiting, so
nothing staged before it reaches the new run. It also clears the
[stop word](@ref g-stop-word).

The five recording keywords are [`init!`](@ref)'s, and configure the run this
call opens. The new run keeps the stopped one's `land_at` instants.

`overlay!` is legal where [`checkpoint`](@ref) is, with the simulation
`initialized` or `stopped`. Otherwise it is refused as `ServiceLifecycle`. A
recording keyword out of range is refused as `ArgumentInvalid`. The condition
resolves before anything is written, and one that does not resolve is refused as
`ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`.

A throw inside the settling, an `InterruptException` included, arrives as a
`StepError` with host `:overlay`. It leaves the simulation `built` with no trace
header, as a failed [boundary zero](@ref g-boundary-zero) does. Any other throw
after the refusals, an interrupt included, also leaves the simulation `built`.
"""
function overlay!(sim::Simulation, condition = set(); trace = true, @nospecialize(log_signals = true),
                  log_status = true, log_every = 1, log_max = 65536)
    _assert_lifecycle(sim, :overlay!, REST_LEGAL)
    recording = _recording(sim, :overlay!, trace, log_signals, log_status, log_every, log_max)
    plan = resolve_condition(condition, sim.model.deployment.build, Float64;
                             base = _held_stores(sim.model.executor))   # the refusals precede every write
    # the settling re-publishes the run's last ordinal
    _open!(hooks -> overlay!(sim.model, plan; hooks), sim, :overlay!, recording,
           sim.run.boundary - 1, sim.run.land_at, sim.run.last_drain)
end

# Design: §9.2, §12.3, §12.6, D-230, D-261, D-274, D-318, D-319, D-579, D-581,
# D-584.
"""
    restore!(sim::Simulation, cp::Checkpoint; land_at = nothing, trace = true,
             log_signals = true, log_status = true, log_every = 1,
             log_max = 65536) -> Nothing
    restore!(sim::Simulation, model_state::ModelState{Float64};
             land_at = nothing, trace = true, log_signals = true,
             log_status = true, log_every = 1, log_max = 65536) -> Nothing

Restore a [checkpoint](@ref g-checkpoint) into the simulation, and open a fresh
run from it.

To start again from a saved state, call [`checkpoint`](@ref), then `restore!`,
then [`run!`](@ref).

`restore!` drops every [batch](@ref g-batch) still waiting and clears the
[stop word](@ref g-stop-word). It opens a fresh run with the checkpoint as its
[trace header](@ref g-trace-header), and copies the state back. It then
publishes one [snapshot](@ref g-snapshot) at the checkpoint's `t`. The
[input mode](@ref g-input-mode) returns to `:live`.

No [boundary zero](@ref g-boundary-zero) runs, so an event
[holding](@ref g-edge-semantics) at the checkpoint does not fire again. The
clock comes with the checkpoint, so the next [step](@ref g-step) is the
original's next step and the [boundary](@ref g-boundary) ordinal continues the
original's count. A run that `t_end` ended inside a step no longer matches one
that never ended, nor does an adaptive one that a
[stop request](@ref g-stop-request) ended at a [`t*`](@ref g-t). A fixed-step
method goes on with the rest of the step, and an adaptive one with a step of its
own choice.

The checkpoint's `land_at` instants come with it too. The `land_at` keyword
replaces them, and `()` clears them.

`restore!(sim, model_state)` takes a [`ModelState`](@ref) prepared on a
standalone [`Model`](@ref) into the simulation. It opens a fresh trajectory at
the state's time, with the `land_at` of the keyword alone. The restored boundary publishes under
ordinal 0, as boundary zero's does, since a standalone model published nothing
and there is no count to continue.

The five recording keywords are [`init!`](@ref)'s, and configure the run this
call opens.

`restore!` is legal where `init!` is. It is refused as `ServiceLifecycle` while
`running`, and once `errored`. A recording keyword out of range is refused as
`ArgumentInvalid`, and so is a `land_at` instant that is not a finite real, the
keyword's or a checkpoint's.

A checkpoint whose [fingerprint](@ref g-fingerprint) or deployment does not
match this simulation is refused as `CheckpointMismatch`, and one built by hand,
with a time or a last [drain](@ref g-drain) that no run from its origin reaches,
as `ArgumentInvalid`. These refusals are all collected into one throw before any
write. A `ModelState` taken at a scalar other than
`Float64` is refused as `CheckpointMismatch`.

A throw inside the copy or the publication arrives as a `StepError` with host
`:restore`, an `InterruptException` included, and leaves the simulation
`built`. Any other throw after the refusals, an interrupt included, also leaves
the simulation `built`.
"""
function restore!(sim::Simulation, source::Union{Checkpoint,ModelState};
                  @nospecialize(land_at = nothing), trace = true, @nospecialize(log_signals = true), log_status = true, log_every = 1, log_max = 65536)
    model_state = source isa Checkpoint ? source.state : source
    model_state isa ModelState{Float64} || refuse(CheckpointMismatch(
        what = :scalar, expected = typeof(model_state.t), found = Float64))
    _assert_lifecycle(sim, :restore!, STOPPED_SIM_LEGAL)
    recording = _recording(sim, :restore!, trace, log_signals, log_status, log_every, log_max)
    instants = _land_at_instants(:restore!, land_at !== nothing ? land_at :
                                            source isa Checkpoint ? source.land_at : ())
    diags = Diagnostic[]
    _check_checkpoint!(diags, sim.model, model_state)
    _check_clock!(diags, :restore!, source)
    refuse_any(diags)
    # a model's state starts a trajectory, its restored boundary under ordinal 0 and no drain known
    _enter_checkpoint!(sim, :restore!, recording,
                       source isa Checkpoint ? source : Checkpoint(model_state, 1, instants, nothing),
                       instants)
end

# Design: §12.3, §12.6, §12.7, D-230, D-274, D-317, D-584.
# A checkpoint is taken after its boundary's publication, so its ordinal is one
# past that boundary's, and the step back re-publishes under the same ordinal.
"""Open a run from `cp` with the instants `land_at`, under `feed` where a recording is attached."""
_enter_checkpoint!(sim::Simulation, op::Symbol, recording::Recording, cp::Checkpoint,
                   land_at::Vector{Float64}, feed...) =
    _open!(hooks -> _restore_state!(sim.model, cp.state; hooks), sim, op, recording,
           cp.boundary - 1, land_at, cp.last_drain, feed...)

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
    _assert_lifecycle(sim, :trim!, STOPPED_SIM_LEGAL)
    origin = _origin(:trim!, t0, sim.model.deployment)
    _trim!(sim.model, problem, baseline, origin, backend,
           condition -> init!(sim, condition; t0 = origin))
end

trim!(sim::Simulation, other; kw...) = trim!(sim.model, other; kw...)

# Design: §14, §14.10, D-319, D-581.
"""
    linearize(sim::Simulation, tap_set::Taps; about = nothing,
              t0 = nothing) -> Linearization

Return the linearization of the simulation's model at an operating point.

By default the operating point is `checkpoint(sim)`, the simulation's state at
the [boundary](@ref g-boundary) its clock rests on. `about`, a
[condition](@ref g-condition) with `t0` beside it, places the operating point
anywhere else. The query runs the model's method over that point and writes
nothing on the simulation. The keywords mean what they mean on the model's
method.

The default form is legal where [`checkpoint`](@ref) is. It is refused as
`ServiceLifecycle` unless the simulation is `initialized` or `stopped`. The `about` form
is legal where [`init!`](@ref) is. A second argument that is not a tap set from
[`taps`](@ref) is refused as `ArgumentInvalid`, and so is a `t0` without
`about`.

A throw of model code inside an evaluation arrives as a `StepError` with host
`:linearize`, and leaves the simulation as it was.
"""
function linearize(sim::Simulation, tap_set::Taps; about = nothing, t0 = nothing)
    _check_about_time(about, t0)
    # The gate runs before any resolution and names `linearize` for both forms (§14).
    _assert_lifecycle(sim, :linearize, about === nothing ? REST_LEGAL : STOPPED_SIM_LEGAL)
    operating_point = about === nothing ? checkpoint(sim).state : nothing
    _linearize(sim.model, tap_set, operating_point, about, t0)
end

linearize(sim::Simulation, other; kw...) = linearize(sim.model, other; kw...)

# Design: §12.7, Appendix C, D-101, D-217, D-274, D-317, D-319, D-584.
# The refusals of the two checkpoints throw before any record is read, since a
# record resolved through a schema the model contradicts reports noise.
"""
Compile `trc` into a `ReplayFeed` against this layout, placed past the drains that the state of
`from` has seen, or throw a `DiagnosticError` of its refusals.
"""
function _compile_feed(sim::Simulation, trc::Trace, from::Checkpoint = trc.header)
    faces = Symbol[f for (f, _) in sim.model.executor.act.layout.root_inputs]
    diags = Diagnostic[]
    _check_checkpoint!(diags, sim.model, trc.header.state)
    from === trc.header || _check_checkpoint!(diags, sim.model, from.state)
    _check_clock!(diags, :replay!, from)
    from.state.t₀ == trc.header.state.t₀ || push!(diags, CheckpointMismatch(
        what = :clock, name = :t₀, expected = trc.header.state.t₀, found = from.state.t₀))
    t = from.state.t
    trc.header.state.t ≤ t ≤ trc.last_boundary || push!(diags, CheckpointMismatch(
        what = :clock, name = :t, expected = (trc.header.state.t, trc.last_boundary), found = t))
    _check_schemas!(diags, faces, trc.schemas)
    refuse_any(diags)
    writers = Writer[Writer(sim.model.executor, tag, schema) for (tag, schema) in trc.schemas]
    records = _compile_records!(diags, writers, trc)
    refuse_any(diags)
    last_drain = something(trc.last_drain, -Inf)
    # The state can stand past a drain that it never saw, since a step that was
    # cut can pass over it (§10.5). With none known, its time stands in, and it
    # precedes the drain of the step that starts there.
    seen(drain) = from.last_drain === nothing ? drain < t : drain ≤ from.last_drain
    ReplayFeed(writers, records, 1 + count(record -> seen(record.t), records), copy(trc.end_times), 1,
               Inf, last_drain, trc.last_boundary, seen(last_drain))
end

# Design: §11.5, §12.6, §12.7, D-101, D-217, D-218, D-260, D-261, D-274, D-527,
# D-579, D-584.
"""
    replay!(sim::Simulation, trc::Trace; from::Checkpoint = trc.header,
            trace = true, log_signals = true, log_status = true, log_every = 1,
            log_max = 65536) -> Nothing

Open a run that takes its inputs from a recording.

`replay!` advances nothing. It restores the
[trace's header](@ref g-trace-header) as [`restore!`](@ref) does, with no
[boundary zero](@ref g-boundary-zero), and attaches the recording. The
simulation is then `initialized`, in the `:replay`
[input mode](@ref g-input-mode). [`run!`](@ref) replays to the recording's end,
and [`step!`](@ref) replays part of it.

```julia
replay!(sim2, trc)
run!(sim2)                    # the whole recording

replay!(sim2, trc)
step!(sim2; t_until = 100.0)  # its first 100 s
live!(sim2)                   # drop the rest
run!(sim2; t_end = 130.0)     # and go on live
```

A [replay](@ref g-replay) runs the ordinary loop. At each [step](@ref g-step)'s
start the loop applies the recording's [batches](@ref g-batch) whose time the
clock has reached, verbatim, and the trajectory is bit-identical to the recorded
one, up to a step that the replay's own `t_end` cuts. The run lands on the
recording's `land_at` instants. A model with changed parameters takes the same
steps under a fixed-step method. Under an adaptive one it takes its own, and a
batch then lands less than one step late. [Devices](@ref g-device) run under `run!` and
read [snapshots](@ref g-snapshot) as in any run. What a live writer stages is
discarded with a `ReplayDiscardedStaging` warning, at the next step's start or as
the advance ends. A batch staged before `replay!` is dropped silently, as under
`restore!`.

The recording bounds every advance while it stays attached. An advance halts
once it has made the recording's last [drain](@ref g-drain) and stands at or
past the recording's last [boundary](@ref g-boundary). It also halts at the end
time in force in the recording there, where it cuts its step. A replay that
takes other steps than the recording passes the last boundary by part of a step
where no recorded end time cuts it. An adaptive method can take others on a
model with changed parameters, or past a `t_end` of the replay's own. The halt
leaves the simulation `initialized`, and the mode returns to `:live`. A
recording that ended in a failure replays into the failing step, unless the
clock's limit refused that step before its drain, a `ClockLimit` with the reason
`:range`. The replay then halts where that step would have started.
[`live!`](@ref) detaches the recording earlier.

An advance that a termination source ends leaves the simulation `stopped`, as in
any run. Short of the recording's end, the recording stays attached. A live run
that ignored some [stop requests](@ref g-stop-request) replays under the same
`ignore_stop_requests`, passed to `run!` or `step!`.

`from` starts the replay from another [checkpoint](@ref g-checkpoint) than the
header, at the recording's `t₀` and at a time the recording covers. The records
past the last drain that its state has seen apply. Where the checkpoint knows of
none, those from its time on do.

- `from = cp`, a checkpoint the recording passed through, seeks to it.
- `from = checkpoint(sim)` replays onto the simulation's state as it stands. A
  model with changed parameters, initialized under the recording's
  [condition](@ref g-condition), then replays the recorded inputs. A replay that
  `t_end` stopped goes on, and applies the batches that its last step passed
  over.

The new run has a [log](@ref g-log) and a [trace](@ref g-trace) of its own. The
trace's header is the checkpoint the replay started from. The replayed batches
are recorded again, and a live continuation's follow them. Under `trace = false`
nothing is recorded.

`replay!` is refused as `ServiceLifecycle` while `running`, and once `errored`,
as `init!` is. A recording keyword out of range is refused as
`ArgumentInvalid`, and so is a `land_at` instant of the header's that is not
finite. A header or a `from` that does not match this simulation is
refused as `CheckpointMismatch`, and so is a `from` off the recording's clock. A
`from` built by hand, with a time or a last drain that no run from its origin
reaches, is refused as `ArgumentInvalid`, and a writer's [face](@ref g-face) the
model lacks as `ReplaySchemaMismatch`. The records' own mismatches, such as
`ReplayUnknownFace`, are then collected into one throw. Every refusal comes before any write.

# Keywords

- `from`: the [`Checkpoint`](@ref) the replay starts from.
- `trace`, `log_signals`, `log_status`, `log_every`, `log_max`: as for
  [`init!`](@ref), with the same defaults.
"""
function replay!(sim::Simulation, trc::Trace; from::Checkpoint = trc.header, trace = true,
                 @nospecialize(log_signals = true), log_status = true, log_every = 1, log_max = 65536)
    _assert_lifecycle(sim, :replay!, STOPPED_SIM_LEGAL)
    recording = _recording(sim, :replay!, trace, log_signals, log_status, log_every, log_max)
    instants = _land_at_instants(:replay!, trc.header.land_at)
    feed = _compile_feed(sim, trc, from)
    _enter_checkpoint!(sim, :replay!, recording, from, instants, trc.schemas, feed)
end

# Design: §12.6, §12.7, D-218, D-260, D-561.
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
`t = 110`, open it with `replay!(sim2, trc)`, advance with
`step!(sim2; t_until = 100.0)`, inspect, `live!`, and fly the last ten seconds
again.

`live!` is legal only on an `initialized` simulation in the `:replay` mode. It
is refused as `ServiceLifecycle` in any other lifecycle state. A simulation
already `:live` is refused as `ArgumentInvalid`, since it has no recording to drop.
"""
function live!(sim::Simulation)
    _assert_lifecycle(sim, :live!, ADVANCE_LEGAL)
    run = sim.run
    run.feed === nothing && refuse(ArgumentInvalid(call = :live!, reason = :not_replaying, text =
        "live! on a simulation whose input mode is already `:live` — there is no " *
        "recording to drop, and a silent no-op would let a caller believe one was " *
        "attached (§12.7, D-561)"))
    run.feed = nothing
    nothing
end

# Design: §10.3, §10.4, §10.7, §11.1, §11.2, §11.3, §11.8, §12.1, §12.2, §12.4,
# §12.6, §13.4, §13.5, §13.6, D-218, D-255, D-260, D-268, D-269, D-310, D-316,
# D-317, D-445, D-449, D-570, D-573, D-574, D-576, D-579, D-586, D-588, D-591.
"""
    run!(sim::Simulation; pace = Inf, margin = 0.004, lead = 0.01, t_end = Inf,
         ignore_stop_requests = ()) -> Nothing

Advance the simulation [step](@ref g-step) by step until a termination source
ends the run.

`run!` blocks its caller until the run ends. A step applies the staged inputs
at its start, integrates and settles every [boundary](@ref g-boundary) it
reaches. It publishes a [snapshot](@ref g-snapshot) at each.

The run ends when one of four sources fires. The first is `t_end`. The second is
an honoured [stop request](@ref g-stop-request) holding in a published snapshot.
The third is a stop through the [control plane](@ref g-control-plane), and the
fourth the departure of a [`required`](@ref g-required) [device](@ref g-device),
both seen at a step's start. A stop request ends the run at the boundary that
published it, an event boundary inside a step included, and that snapshot is the
final one. The run ends at `t_end` itself, whose step is cut there, and a step
that ends within 4 ulps of it is not cut. The steps before the first one cut are
those of a run with a later `t_end`. Under an adaptive method the cut step can
take the place of several shorter ones. Where the method rejects the cut length,
the run can take several steps of its own to `t_end` instead.

`run!` initializes each [rostered](@ref g-roster) device as the run starts and,
unless its `init!` throws, gives it a task of its own. `run!` shuts each one
down once its loop has returned or thrown, or once its `init!` has thrown. It
leaves out a device whose task an earlier run abandoned at the `join_timeout`,
for as long as that task lives, and reports it as `DeviceUnavailable`. The loop
itself runs on the [calling task](@ref g-calling-task). The run leaves the
simulation `stopped`, with the record that says why readable through
[`termination`](@ref).

In the `:replay` [input mode](@ref g-input-mode) the recording also bounds the
run. A run that reaches the recording's end halts `initialized`,
with no [termination record](@ref g-termination-record), and the mode turns
`:live`.

A failure inside a step leaves the simulation `errored` instead, the cause
kept on the record. A fault in the loop outside a step leaves it `stopped`,
the cause kept on the record alike. With no device rostered, `run!` then
rethrows the failure. With one or more, it logs the failure and returns. Ctrl-C
is a stop. The loop holds it until the step in flight has published, or catches
it at a step's start or during a pause, and it ends the run `stopped` with
`ControlRequestedStop(:interrupt)`. Only the throw Julia forces after repeated
Ctrl-C can cut a step, and that step is a failure like any other.

A `pace` of `Inf`, the default, never waits, and `1` is real time.
[`pace!`](@ref) and [`margin!`](@ref) retune the pace and the margin during the
run.

`t_end` and `ignore_stop_requests` declare this call's
[stop policy](@ref g-stop-policy) alone, validated per call. The default
`ignore_stop_requests = ()` honours every request. A live run with `t_end = Inf`
and no honoured request ends only through the control plane, Ctrl-C included, or
as a required device leaves. It is allowed, and the loop reports `UnboundedRun` into its own
[diagnostic cell](@ref g-diagnostic-cell).

The pace inserts wall time between steps and nothing else, so a paced run is
bit-identical to an unpaced one given the same inputs. A step's start reached past
its deadline leaves [debt](@ref g-pacing), and debt past 100 ms of wall time is
forgiven with a `DebtReanchor` warning in the loop's cell. Every snapshot's
[status](@ref g-framework-status) carries the pacer's record.

A paced run waits only once the steps since its last wait span `lead` seconds
of wall time. It computes the steps between two waits back to back, ahead of
the wall clock. A staged input or a change of the controls can therefore sit for
`lead`, rounded up to whole steps, before a step takes it. A device that
waits on snapshots can miss some of those between two waits. A `lead` of `0`
waits at every step.

Of the two keywords that shape the waits, `lead` is the one to choose. `0` suits
hardware in the loop and exact step timing, and takes a whole core where steps
span no more than `margin` on the wall clock. The default suits other runs. A
`lead` of more steps takes less processor time and lets an input wait longer.
One that rounds up to two steps or more in under 10 ms takes more processor
time than the default, up to a whole core, and still runs steps early.

`margin` covers how late the system wakes a sleeping thread, and its default
suits nearly every run. A larger one takes more processor time. The pacer's
record counts in `oversleeps` the waits whose sleep ended past the deadline, and
sums in `overslept` the seconds they were late. Where many of the `waits` are
oversleeps, `margin` is too small, a device keeps the loop's thread busy, or
Julia's first task, which runs the prompt, computes while another task makes the
run. Only the first calls for a larger `margin`. A run called at the prompt does
not meet the last. On Windows a run asks for a timer of 1 ms while it lasts. It
also has Windows honour such a timer while the window is minimized or covered,
which stays so for the process.

With fewer threads than rostered devices plus one, the loop reports
`ThreadBudget` into its cell. The threads counted are the default pool's, and the
loop's own where `run!` is called on an interactive thread. The prompt is on one,
unless Julia starts without any.

`run!` needs an `initialized` simulation, which [`init!`](@ref) or another call
that opens a run leaves. In any other state it is refused as `ServiceLifecycle`.
A keyword out of range is refused as `ArgumentInvalid`, and an ignored path that
names no requester as `StopRequestInvalid`.

# Keywords

- `pace`: simulated seconds per wall-clock second, a positive real.
- `margin`: the seconds of each pacing wait spent spinning rather than sleeping,
  a non-negative real.
- `lead`: the seconds of wall time that the steps between two pacing waits span,
  a non-negative finite real.
- `t_end`: the time at which this advance ends the run, a non-negative real, or
  `Inf`.
- `ignore_stop_requests`: the stop requests this advance does not honour, `:all`
  or an iterable of the requesting [components](@ref g-component)' paths.
"""
function run!(sim::Simulation; pace = Inf, margin = 0.004, lead = 0.01, t_end = Inf,
              ignore_stop_requests = ())
    _assert_lifecycle(sim, :run!, ADVANCE_LEGAL)
    p, margin_seconds = _pace_value(pace, :run!), _margin_value(margin, :run!)
    pacer = Pacer(_lead_value(lead))
    policy = _bind_policy(sim, t_end, ignore_stop_requests, :run!)
    # A `:replay` run is bounded by the recording, so the warning would be false
    # there (D-218).
    requesters = sim.model.executor.act.layout.requesters
    mode(sim) === :live && isinf(policy.t_end) && all(r -> r.path in policy.ignored, requesters) &&
        report_cell!(_loop_writer(sim.data_plane).diag, UnboundedRun(policy.t_end, copy(policy.ignored)))
    @atomic sim.control.stop_source = nothing
    @atomic sim.control.pace = p
    @atomic sim.control.margin = margin_seconds
    # unbounded, since a live run ends only by a §13.5 source, and `_advance!`
    # halts a replaying one with the recording (D-218)
    _run_body!(sim, policy, typemax(Int), Inf, pacer)
    nothing
end

# Design: §12.6, §12.7, D-218, D-260, D-584.
# Callers skip it on an errored exit, which leaves the recording attached.
"""Detach the recording once the run has reached its end."""
function _settle_mode!(sim::Simulation)
    run, clock = sim.run, sim.model.executor.clock
    feed = run.feed
    feed === nothing && return nothing
    _halts!(feed, clock.t, _origin_clock(clock.t₀)) && (run.feed = nothing)
    nothing
end

# Design: §10.7, §11.1, §11.3, §12.2, §12.4, §12.6, §12.7, §13.4, §13.5, §13.6,
# D-101, D-201, D-203, D-218, D-261, D-268, D-269, D-310, D-316, D-317, D-527,
# D-580, D-586.
# The body is masked, and interrupts land only inside the two `try`s that unmask,
# the loop's here and `_tail!`'s. Leaving either masks again (see `_advance!`),
# so nothing between them can be cut.
#
# No roster change lands from the door that opens a run to the run's end (see
# `attach!`), so the loop and the tail read `plane.roster` and `plane.writers`
# as the door found them, and take no roster lock.
"""
Advance from the freeze to the terminal store, at most `steps` steps or to `t_halt`, `step!` with
no `pacer` and no devices, and log a loop failure if a device is rostered, else rethrow it.
"""
function _run_body!(sim::Simulation, policy::StopPolicy, steps::Int, t_halt::Float64,
                    pacer::Union{Nothing,Pacer})
    plane, control = sim.data_plane, sim.control
    stepped = pacer === nothing
    roster = stepped ? () : copy(plane.roster)      # read once (§11.3)
    live, tasks = stepped ? () : RosterEntry[], nothing   # to release, with tasks once spawned
    source, cause = nothing, nothing          # what ended the run: a stop, or the loop's throw
    logged_cause = nothing                    # `cause` and its backtrace, when not rethrown
    # for the device tasks (see `_report_failure!`), and unallocated where there are none
    last_take = stepped ? nothing : Ref(false)
    Base.sigatomic_begin()
    @atomic :release control.running = true   # the freeze
    # every `run!`, since `pace!` can pace one that starts unpaced (§10.7)
    granted, honoured_hidden = stepped ? (false, true) : _request_fine_timer()
    try
        Base.sigatomic_end()
        if !stepped
            _warn_coarse_timer(granted, honoured_hidden)
            # the default pool's threads, and the loop's own outside it (§12.2)
            threads = Threads.nthreads() + (Threads.threadpool() === :interactive)
            report_thread_budget!(plane, threads)
            _init_devices!(sim, roster, live)
            @atomic control.stopped = false
            # Masked, so a deferred interrupt raises with every task spawned and
            # registered, and the tail can join them (§12.4).
            Base.sigatomic_begin()
            tasks = _spawn!(live, last_take)
            _register_tasks!(live, tasks)
            Base.sigatomic_end()
        end
        source = _advance!(sim, policy, steps, t_halt, pacer)
    catch err
        if err isa InterruptException         # a stop, never a `LoopError` (§12.4, D-268)
            source = _interrupt_source(sim, policy.ignored)
        else
            cause = err
            isempty(roster) && rethrow()      # §13.4's disposition, by the roster (D-268)
            logged_cause = (err, catch_backtrace())
        end
    finally
        # a `step!` whose steps ran out leaves the run open, with nothing to release or sweep
        ends = !stepped || source !== nothing || cause !== nothing
        try
            ends && _tail!(sim, live, tasks)
        finally                               # whatever the tail throws, the run ends
            granted && _release_fine_timer()
            _discard_late_staging!(sim)       # §12.7: a replay's staging past its last drain
            stepped || @lock control.wake (last_take[] = true)
            residue = ends ? _sweep_tail!(sim) : nothing   # the run's last take (§11.8)
            foreach(writer -> writer.task = nothing, plane.writers)
            cause === nothing ? _settle_mode!(sim) : (source = LoopError(cause))
            # with no source the advance halted, and the run reads `initialized`
            source === nothing || (sim.run.termination = _record(sim, policy, source, residue))
            @atomic :release control.running = false   # once, after the record and the model's flag
            ends && _present_residue(residue)   # last, so a throwing logging backend cuts nothing else
        end
        Base.sigatomic_end()                  # an interrupt since the unmasked stretch raises here, raw
    end
    logged_cause === nothing ||
        @error "the run ended on a loop error; the cause is retained on termination(sim) (§13.5, §13.6)" *
               " and the simulation refuses every advance (§12.6)" exception = logged_cause
    nothing
end

# Design: §12.2.
# `threads` is an argument so a test can drive the check below the machine's
# count.
function report_thread_budget!(plane::DataPlane, threads::Int)
    device_tasks = length(plane.roster)
    threads < device_tasks + 1 &&
        report_cell!(_loop_writer(plane).diag, ThreadBudget(threads, device_tasks))
    nothing
end

_register_tasks!(entries::Vector{RosterEntry}, tasks::Vector{Task}) =
    (for (entry, task) in zip(entries, tasks); _handle(entry).writer.task = task; end; nothing)

# --- §12.4's run bracket: the init bracket, the tail and the sweep -----------

# Design: §11.6, §12.4, D-567, D-571.
# Entered unmasked. An interrupt waits for the report and the stop, as at a failed `init!`.
"""Report a device that an earlier run's task still holds, and stop a run that requires it."""
function _leave_out!(sim::Simulation, entry::RosterEntry)
    Base.sigatomic_begin()
    absence = DeviceUnavailable(entry.required)
    report!(entry, absence)
    entry.required && _request_stop!(sim.control, DeviceDeparted(_who(entry), :unavailable))
    # with a stop pending no step takes it, and the run's end logs it
    (@atomic sim.control.stop_source) === nothing && _log_failure(entry, absence)
    Base.sigatomic_end()
    nothing
end

# Design: §11.1, §11.6, §12.4, D-268, D-567, D-569, D-570, D-571.
# Each entry joins `live` before its `init!` and leaves it once released, so an
# escaping interrupt leaves in `live` exactly the entries `_tail!` releases.
"""
Run in roster order the `init!` of each entry that no old task holds, and fill `live` with
the entries to spawn.
"""
function _init_devices!(sim::Simulation, roster, live)
    for entry in roster
        _abandoned(_handle(entry)) && (_leave_out!(sim, entry); continue)
        push!(live, entry)
        try
            invokelatest(init!, entry.dev)    # (see `invoke_declaration`)
        catch err
            Base.sigatomic_begin()            # released and unlisted as one, so none is released twice
            to_log = Tuple{DiagValue,Vector}[]
            err isa InterruptException ||
                push!(to_log, (DeviceCrash(err, entry.required), catch_backtrace()))
            unreleased = _shutdown!(entry)
            pop!(live)
            unreleased === nothing || push!(to_log, unreleased)
            # addressed by the entry: no task holds a handle yet (§12.4)
            foreach(caught -> report!(entry, first(caught)), to_log)
            if err isa InterruptException
                _request_stop!(sim.control, ControlRequestedStop(:interrupt))   # the operator's stop (§12.4, D-268)
            elseif entry.required
                _request_stop!(sim.control, DeviceDeparted(_who(entry), :init_failed))
            end
            # with a stop pending no step takes them, and the run's end logs them
            (@atomic sim.control.stop_source) === nothing && foreach(to_log) do (failure, backtrace)
                _log_failure(entry, failure; exception = (failure.cause, backtrace))
            end
            Base.sigatomic_end()
        end
    end
    nothing
end

# Design: §12.1, §12.3, §12.4, §13.6, D-268, D-570.
"""Set the sticky status, clear the pause and a departure, and wake every waiter, idempotently."""
function _finish!(sim::Simulation)
    control = sim.control
    @lock control.wake begin
        @atomic control.stopped = true
        @atomic control.paused = false
        # A departure ends no run but its own, and a halted replay's `step!` reads the word.
        source = @atomic control.stop_source
        source isa DeviceDeparted && @atomicreplace control.stop_source source => nothing
        notify(control.wake)
    end
    nothing
end

# Design: §12.4, D-198, D-203, D-268, D-564.
# Entered masked, and masked again whenever its `try` is left (see `_advance!`).
# An interrupt skips the `unblock!` it cuts, or drops the time of joins begun, and
# the loop resumes past the `unblock!`s begun and the entries settled.
"""
Wake every waiter, then `unblock!` each entry and join its task, or `shutdown!` it here
where `tasks` is `nothing`.
"""
function _tail!(sim::Simulation, entries, tasks::Union{Nothing,Vector{Task}})
    try Base.sigatomic_end() catch end          # an interrupt pending here asked for this stop alone
    unblocked = Ref(tasks === nothing ? length(entries) : 0)   # entries whose `unblock!` began
    settled, joining = 0, false                 # entries joined, reported or shut down, and whether that began
    while true
        try
            _finish!(sim)                       # masked, so no interrupt leaves `wake` locked
            for i in unblocked[]+1:length(entries)
                _unblock!(entries[i], unblocked)
            end
            Base.sigatomic_end()
            deadline = joining ? 0.0 : time() + sim.control.join_timeout
            joining = true
            for i in settled+1:length(entries)
                released = tasks === nothing || _join(tasks[i], deadline)
                Base.sigatomic_begin()          # settled as one with its release or report, so neither repeats
                tasks === nothing && _release!(entries[i])
                released || _abandon!(sim, entries[i], tasks[i])
                settled = i
                Base.sigatomic_end()
            end
            return nothing
        catch err
            err isa InterruptException || rethrow()
        end
    end
end

"""Run the `shutdown!` of a device never spawned, and report its failure."""
function _release!(entry::RosterEntry)
    caught = _shutdown!(entry)
    caught === nothing || report!(entry, first(caught))
    nothing
end

# `timedwait` refuses a `pollint` under 1 ms.
"""Whether `task` is done by `deadline`, a `time()`, waiting for it until then."""
function _join(task::Task, deadline::Float64)
    remaining = deadline - time()
    istaskdone(task) ||
        (remaining > 0 &&
         timedwait(() -> istaskdone(task), remaining; pollint = clamp(remaining, 0.001, 0.01)) === :ok)
end

# Design: §11.6, §12.4, D-203, D-571.
# No lock on `plane.abandoned`, since `attach!` is refused while a run is open.
"""Report `task` as past its join, and revoke its device's handle while it lives."""
function _abandon!(sim::Simulation, entry::RosterEntry, task::Task)
    abandoned = sim.data_plane.abandoned
    filter!(((_, old),) -> !istaskdone(old), abandoned)
    push!(abandoned, (entry.dev, task))
    @atomic :release _handle(entry).abandoned = task
    snapshot = _published(sim)                  # after init!, never nothing (§14.5)
    report_cell!(_loop_writer(sim.data_plane).diag,
                 DeviceJoinTimeout(_who(entry), sim.control.join_timeout,
                                   _seconds(snapshot.t), snapshot.boundary))
end

# Design: §11.8, D-201, D-203.
"""
Fold every writer's cell into its account a last time, and return the status record of each
writer with something past the last drain.
"""
function _sweep_tail!(sim::Simulation)
    writers = sim.data_plane.writers
    foreach(_fold!, writers)
    _fold!(last(writers), sim.model.step_diag)   # the model's own cell (§11.8, D-317)
    WriterStatus[_writer_status!(writer, :none) for writer in writers
                 if !isempty(writer.recent) || writer.suppressed !== NO_COUNTS]
end

# Design: §12.4, D-201, D-203.
function _present_residue(residue::Vector{WriterStatus})
    for record in residue
        for occurrence in record.recent
            @warn "$(nameof(typeof(occurrence))) from $(record.who), past the final " *
                  "snapshot's account: $(message(occurrence))"
        end
        suppressed_count = sum(record.suppressed)
        suppressed_count > 0 &&
            @warn "$suppressed_count more suppressed occurrence(s) from $(record.who) past " *
                  "the final snapshot's account (§11.8)"
    end
    nothing
end

# Design: §11.2, §11.4, §13.5, D-317.
# A door ignores nothing, since nothing reads `settled!`'s return there.
"""The simulation's `StepHooks`, one per advance and one per door."""
struct LoopHooks{S<:Simulation} <: StepHooks
    sim::S
    pacer::Union{Nothing,Pacer}     # the run's, `nothing` under `step!` and every door (§10.7)
    ignored::Vector{String}         # the requester paths the advance ignores (D-547)
end

# Design: D-318.
_claimed_gate(::Model, ::LoopHooks, ::Symbol) = nothing

# Design: §10.2, §10.3, §11.2, §11.4, §13.4, §13.5, D-317, D-447, D-452.
# The return, whether a batch reached the table, is the stepper's discontinuity.
step_start!(hooks::LoopHooks) = drain!(hooks.sim)

# Design: §11.2, §11.4, §13.4, §13.5, D-317.
# The model learns only whether an honoured request holds. The loop reads which
# one again off the snapshot.
settled!(hooks::LoopHooks) =
    (publish!(hooks.sim, hooks.pacer);
     _stop_hit(hooks.sim, hooks.ignored) !== nothing)

# Design: §12.2, D-535.
# Not zero, a yield at every step: one on the thread that runs Julia's event
# loop costs about 12 µs, and a step of a small model a third of one.
"""The wall time between two yields of a loop without devices, in nanoseconds."""
const YIELD_INTERVAL_NS = 10_000_000
# Design: §12.2, D-575.
"""The same for a loop with devices, whose tasks get a turn in each wait of the pacer too."""
const DEVICE_YIELD_INTERVAL_NS = 1_000_000

# The step loop, shared by both advance entries (§12.6: a stepped simulation is
# bit-identical to a run one because this is the same code) — returns
# the §13.5 source, `nothing` exactly when the advance halted, by `steps` or
# `t_halt` under `step!` or by the recording in `:replay`. The
# consultation order is normative (D-203; the recorded source of a boundary
# where two sources hold is the first in it): the stop word at a step's start
# (§12.1 — the loop never stops mid-step, so a stop observed here leaves the
# last published boundary as the final snapshot, §12.4(1)); `t_end` reached;
# and the stop requests at every publication — the entry check first
# (a boundary-zero or authored condition already terminal advances nothing,
# §13.5), then after each step's own publications, where a hit arrives as
# `run_step!`'s `true` with the step's remainder already abandoned, and the
# requester is read again off the snapshot the hook just published (D-261,
# D-317: never a field of the policy or the cursor). The policy's ignored
# paths are carried to the sampling read in the hooks (D-547).
# A step's start opens with the pause block, ahead of the stop word: the loop
# parks there while paused, and a stop wakes it onto the word's read, so a
# stop issued while paused ends the run with no further step (§12.1, D-268).
# A step's start yields once its interval has passed since the last yield (§12.2,
# D-535, D-575), `DEVICE_YIELD_INTERVAL_NS` for the device tasks on the loop's
# thread, and `YIELD_INTERVAL_NS` without devices, for the task that spawned the
# run. With devices the first step yields too, or a run shorter than the
# interval would end on one thread before any device's `loop` had a turn. A step
# that waits serves the devices in its wait too (see `wait_deadline!`), which
# does not count as a yield here.
# The pacer (§10.7, D-269, D-573), `nothing` from `step!`, which never waits, is
# anchored as the loop starts, re-anchored when the pause block parked (the
# un-pause clears its debt), and waits after the yield where the step's
# deadline ends a burst, the wait's `sleep` or `yield` a further unmask point. It
# reads the control plane at a step's start alone, so a stop or pause issued during
# its wait lands at the next one.
# The model never holds `land_at`. The loop passes it the next instant that a
# step must not cross, the least of the run's own, `t_end` and the recorded end
# time in force. Its own `t_end` ends the run, and the recorded one only halts.
#
# §12.4's mask (D-268): delivery is deferred from the drain through the
# step's last publication, so an operator interrupt never lands mid-boundary.
# The unmask points are the mask's end, after the step's requests were read,
# and the unmasked step's start, the pause block, the yield
# and the pacer's wait among them. An interrupt landing at one leaves the loop
# for `_run_body!`'s arm, which makes it a stop (`_interrupt_source`). A step
# that throws arrives there as the `StepError` the model's catch built, and
# that throw is the disposition (§12.4, §13.4).
# On Julia 1.13 every `try` exit, normal or not, restores the sigatomic count
# its entry saw, and an exit to an unmasked count raises what is pending, in
# place of the throw it carries. So the step's throw must meet no `try`
# entered unmasked: `_run_body!` enters its own masked, unmasks inside, and is
# masked again in its arm, where the pending interrupt cannot displace the
# failure and is consumed by `_tail!`. The count is per task. A spawned task
# starts at 0, and a masked lock wait leaks nothing to the thread's next task.
# A mask is verified by reading the count after every exit path, with no
# enclosing `try`.
function _advance!(sim::Simulation, policy::StopPolicy, steps::Int, t_halt::Float64,
                   pacer::Union{Nothing,Pacer})
    plane, control, model, run = sim.data_plane, sim.control, sim.model, sim.run
    (; t_end, ignored) = policy
    clock, trc, feed, land_at = model.executor.clock, run.trace, run.feed, run.land_at
    t₀, last_step = _origin_clock(clock.t₀), _steps_past(model.steps, steps)
    hooks = LoopHooks(sim, pacer, ignored)   # one per advance (D-317)
    rostered = !isempty(plane.roster)
    yield_interval = rostered ? DEVICE_YIELD_INTERVAL_NS : YIELD_INTERVAL_NS
    continued = false                         # whether a step of this advance has run
    next_instant = searchsortedfirst(land_at, clock.t)   # the first of `land_at` ahead
    last_yield = rostered ? zero(UInt64) : time_ns()   # zero is long past, so the first step yields
    requester = _stop_hit(sim, ignored)
    pacer === nothing ||                      # the run's first anchor
        anchor!(pacer, clock.t, (@atomic control.pace), _wall_now())
    while requester === nothing
        parked = wait_resume!(control)        # the pause block: an unmask point (§12.4)
        pacer === nothing || !parked || isinf(pacer.pace) ||   # un-pause re-anchors (§10.7)
            reanchor!(pacer, clock.t, (@atomic control.pace), _wall_now())
        source = @atomic control.stop_source
        source === nothing || return source
        t = clock.t
        _reached(t, t_end, t₀) && return EndTimeReached()
        model.steps < last_step && !_reached(t, t_halt, t₀) || return nothing
        feed === nothing || !_halts!(feed, t, t₀) || return nothing
        if time_ns() - last_yield ≥ yield_interval
            yield()
            last_yield = time_ns()
        end
        pacer === nothing ||                  # the pacer's wait: an unmask point (§12.4)
            wait_deadline!(control, pacer, _loop_writer(plane).diag, t, rostered)
        t_stop = feed === nothing ? t_end : min(t_end, feed.t_end)
        while next_instant ≤ length(land_at) && _reached(t, land_at[next_instant], t₀)
            next_instant += 1
        end
        t_cut = next_instant ≤ length(land_at) ? min(t_stop, land_at[next_instant]) : t_stop
        Base.sigatomic_begin()                # §12.4: masked across the boundary sequence
        trc === nothing || _record_end_time!(trc, t, t_stop)
        # A step after the advance's first continues the last one, with nothing
        # written in between (D-447).
        hit = run_step!(model, hooks, t_cut, continued)
        continued = true
        # the snapshot the hook sampled is the latest, so the read repeats it (§13.5, D-317)
        hit && (requester = _stop_hit(sim, ignored))
        Base.sigatomic_end()                  # the mask's end: a deferred raise lands here
    end
    ModelRequestedStop(requester)
end

"""The count of `steps` steps past `taken`, or `typemax(Int)` where it leaves `Int`."""
_steps_past(taken::Int, steps::Int) = taken + min(steps, typemax(Int) - taken)

# Design: §12.4, §13.5, D-268.
"""
The source an interrupted advance records, a request holding in the latest snapshot
first and else the stop word, set to the interrupt's stop unless another source holds it.
"""
function _interrupt_source(sim::Simulation, ignored::Vector{String})
    requester = _stop_hit(sim, ignored)
    requester === nothing || return ModelRequestedStop(requester)
    _request_stop!(sim.control, ControlRequestedStop(:interrupt))
    something(@atomic sim.control.stop_source)
end

# Design: §11.4, §12.4, §12.6, §12.7, §13.4, §13.5, §13.6, D-218, D-255, D-268,
# D-269, D-316, D-561, D-577, D-579, D-580.
"""
    step!(sim::Simulation; steps = nothing, t_plus = nothing, t_until = nothing,
          t_end = Inf, ignore_stop_requests = ()) -> Int

Advance the simulation by whole [steps](@ref g-step), synchronously, and return
the number of steps advanced.

Each step runs exactly as under [`run!`](@ref), so a stepped simulation is
bit-identical to the same steps under `run!`, however the calls divide them. The
staged inputs still apply at each step's start, so `stage!(sim, …)`, then
`step!`, then `latest(sim)` drives a model and checks its response one step at a
time.

A step that a [`t*`](@ref g-t) divides counts once. Under a fixed-step method one
that a `land_at` instant of [`init!`](@ref) cuts counts as two. Under an adaptive
one a count of steps spans no fixed duration.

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
steps advanced, the stopping one counted. A stop inside the last step
requested returns the full count, so read [`lifecycle`](@ref) to detect a stop.
A failure inside the loop leaves the simulation `errored`, and `step!` always
rethrows it. Ctrl-C is a stop, with the one exception [`run!`](@ref) names, a
step cut by the throw repeated Ctrl-C forces.

In the `:replay` [input mode](@ref g-input-mode) the steps take their inputs
from the recording, which bounds the advance. A `step!` that reaches the
recording's end halts, returns fewer steps than asked where some were left, and
turns the mode `:live`. [`replay!`](@ref) says where a [replay](@ref g-replay)
halts.

`steps`, `t_plus` and `t_until` are mutually exclusive, and `step!` advances one
step when none is given. The last two never cut a step. The call halts at the
first step's end at or past the instant, or within 4 ulps of it, so it halts
there exactly where a step ends there, as at a `land_at` instant. A `t_until` at
the current time advances nothing. To stand before an event, give an earlier
instant.

`step!` needs an `initialized` simulation, as `run!` does, and is refused as
`ServiceLifecycle` otherwise. Two of the three, or one out of range, is refused
as `ArgumentInvalid`, and an ignored path that names no requester as
`StopRequestInvalid`.

# Keywords

- `steps`: the number of steps to advance, an integer of at least 1.
- `t_plus`: the duration to cover, a positive finite real, in one step at least.
- `t_until`: the instant to reach, a finite real no earlier than the current
  time.
- `t_end`, `ignore_stop_requests`: this advance's
  [stop policy](@ref g-stop-policy), as for [`run!`](@ref), with the same
  defaults, validated per call.
"""
function step!(sim::Simulation; steps = nothing, t_plus = nothing, t_until = nothing,
               t_end = Inf, ignore_stop_requests = ())
    _assert_lifecycle(sim, :step!, ADVANCE_LEGAL)
    model = sim.model
    t, t₀ = model.executor.clock.t, _origin_clock(model.executor.clock.t₀)
    # own keywords first, then the policy, then the write
    count(!isnothing, (steps, t_plus, t_until)) ≤ 1 ||
        refuse(ArgumentInvalid(call = :step!, reason = :both_given, text =
            "step! takes one of `steps`, `t_plus` and `t_until` — the count, the duration and " *
            "the instant are three spellings of one advance (§12.6)"))
    step_count, t_halt = typemax(Int), Inf
    if t_until !== nothing
        t_until isa Real && isfinite(t_until) && _reached(Float64(t_until), t, t₀) ||
            _refuse_step(:t_until, t_until)
        t_halt = Float64(t_until)
    elseif t_plus !== nothing
        t_plus isa Real && isfinite(t_plus) && t_plus > 0 || _refuse_step(:t_plus, t_plus)
        t_halt = t + Float64(t_plus)
        # a duration the clock cannot tell from none still takes one step
        _reached(t, t_halt, t₀) && ((step_count, t_halt) = (1, Inf))
    else
        given = something(steps, 1)
        _is_count(given, Inf) || _refuse_step(:steps, given)
        step_count = Int(min(given, typemax(Int)))
    end
    policy = _bind_policy(sim, t_end, ignore_stop_requests, :step!)
    steps_before = model.steps
    _run_body!(sim, policy, step_count, t_halt, nothing)
    model.steps - steps_before
end

# The two print the value plain, where `_out_of_range` prints its `repr`.
@noinline _refuse_step(argument::Symbol, @nospecialize(value)) =
    refuse(ArgumentInvalid(call = :step!, reason = :range, argument = argument, value = value, text =
        (argument === :steps ?
         "steps must be an integer ≥ 1, got " :
         argument === :t_until ?
         "t_until must be a finite real at or after the simulation's time — " *
         "the instant spelling — got " :
         "t_plus must be a finite real > 0 — the duration spelling — got ") * invokelatest(sprint, print, value)::String * " (§12.6)"))    # (see `_as_type`)

# Design: §12.1, §12.4, §12.4(2), D-203, D-522.
"""
    stop!(sim::Simulation) -> Nothing

Request a stop of the running loop, issued by the calling code, from any task.

`stop!` sets the [stop word](@ref g-stop-word). The [step](@ref g-step) in
flight completes and publishes. The loop then sees the word at the next step's
start and shuts the run down, with no further [boundary](@ref g-boundary). A loop
waiting in a pause is woken and ends there with no further step.
The source of the [termination record](@ref g-termination-record) is then
`ControlRequestedStop(:code)`. A [device](@ref g-device) issues the same stop
through its [`DeviceHandle`](@ref), with `stop!(handle)`.

The first issuer wins, so a later stop changes nothing. On a `stopped`
simulation `stop!` has no effect, since the word is cleared before the next run
starts. A stop issued before [`run!`](@ref) is dropped too, since `run!` clears
the word as it starts. One issued before [`step!`](@ref) ends that call at once,
with 0 steps advanced and the simulation `stopped`, since `step!` never clears
the word. Calling `stop!(sim)` and then `step!(sim)` therefore closes an open run
without advancing it.
"""
stop!(sim::Simulation) = _request_stop!(sim.control, ControlRequestedStop(:code))

# Design: §12.1, D-268.
"""
    pause!(sim::Simulation) -> Nothing

Pause the loop at the start of its next [step](@ref g-step), from any task and
in any lifecycle state.

`pause!` sets the pause flag of the [control plane](@ref g-control-plane). The
loop reads it at each step's start and waits there, the step in flight completed
and published, until [`resume!`](@ref) or a stop. A `pause!` before
[`run!`](@ref) starts the run paused at its first step, and [`step!`](@ref)
waits the same way. `run!` or a stopping `step!` clears the flag as it shuts
down. A call that opens a run keeps the flag, so `pause!` then `init!`
then `run!` starts paused.
"""
pause!(sim::Simulation) = (@atomic sim.control.paused = true; nothing)

# Design: §12.1, D-268.
"""
    resume!(sim::Simulation) -> Nothing

Clear the pause flag and wake a loop waiting at the start of a
[step](@ref g-step), from any task.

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

The loop reads the pace at each [step](@ref g-step)'s start and applies it
forward, so a change made during a wait takes effect at the next step.
[`run!`](@ref) writes its own `pace` keyword as it starts, and [`step!`](@ref)
never waits, whatever the pace.
"""
pace!(sim::Simulation, p) = (@atomic sim.control.pace = _pace_value(p, :pace!); nothing)

# Design: §10.7, §12.1, D-269, D-588.
"""
    margin!(sim::Simulation, m) -> Nothing

Set the margin, the seconds of each [pacing](@ref g-pacing) wait spent spinning
rather than sleeping, from any task.

`m` is a non-negative real, `0` for pure sleep and `Inf` for pure spin. Anything
else is refused as `ArgumentInvalid`.

`margin!` is legal in any lifecycle state. The margin tunes how a wait is spent,
never its deadline, so a change during a run leaves the pacing schedule as it
was.

Under a margin that is too small, the sleep of many waits ends past the deadline.
The pacer's record in each [snapshot](@ref g-snapshot)'s
[status](@ref g-framework-status) counts those waits in `oversleeps`, and
[`run!`](@ref) names their other causes.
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
# D-250, D-522, D-569.
"""
    attach!(sim::Simulation, dev::AbstractDevice, new_binding::AbstractBinding;
            required::Bool = true) -> DeviceHandle

Add a [device](@ref g-device) to the [roster](@ref g-roster) under a
[binding](@ref g-binding), and return the device's handle.

The roster is fixed from the call that opens a run until the run ends. `attach!`
is therefore legal only while the simulation is `built` or `stopped`. It
registers the device and spawns nothing. The device's task starts with the next
[`run!`](@ref).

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

The run needs the device unless `required = false`. A
[`required`](@ref g-required) device that leaves stops the run, which ends with a
[`DeviceDeparted`](@ref) source. It leaves when its loop returns or crashes, when
its `init!` fails, or when the run has to leave it out. With `required = false` the
run continues without the device, whose claim holds until [`detach!`](@ref). A device
that does its work and returns early, such as one that stages a single value, is
attached with `required = false`.

A device whose task an earlier run abandoned at the `join_timeout` may be attached
again. Until that task ends, the new handle acts on no run and [`run!`](@ref) leaves
the device out. The framework finds the task by the device's instance. It does not see
one of another simulation, nor hardware that a fresh instance finds still held.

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

- `required`: whether the run needs the device, and so stops when it leaves.
"""
function attach!(sim::Simulation, dev::AbstractDevice, new_binding::AbstractBinding;
                 required::Bool = true)
    plane = sim.data_plane
    _assert_lifecycle(sim, :attach!, ROSTER_LEGAL)
    check_binding(new_binding)
    check_device(dev, new_binding)
    for entry in plane.roster                          # identity, before claims (§11.3)
        entry.dev === dev && refuse(AlreadyAttached(device = _typename(dev),
                                                    incumbent = _who(entry),
                                                    binding = _typename(binding(_handle(entry)))))
    end
    claim = is_input(new_binding) ?
        _claim(plane, sim.model.executor.act.layout, new_binding, _typename(dev)) : Symbol[]
    claim_diags = Diagnostic[]
    for face in claim                                 # claims: face exclusivity
        haskey(plane.claimedby.incumbents, face) && push!(claim_diags, ClaimConflict(
            face = face, device = _typename(dev), incumbent = plane.claimedby.incumbents[face]))
    end
    refuse_any(claim_diags)
    # The output side: reads → one gather, resolved before admission commits.
    gatherer = is_output(new_binding) ?
        _compile_binding_reads(reads(new_binding), typeof(new_binding),
                               sim.model.deployment.build) : nothing
    device_id = plane.next_id
    writer = Writer(sim.model.executor, "device $device_id ($(_typename(dev)))", claim; is_device = true)
    hazard = HazardSlot{typeof(sim.model.executor.table)}(nothing)   # scanned for the simulation's life
    handle = DeviceHandle(new_binding, writer, plane.claimedby, sim.control, plane.published, hazard,
                          _blank_snapshot(sim.model.executor.table, sim.model.deployment.build, 0),
                          gatherer, sim.model.deployment.build.structure,
                          sim.model.executor.act.layout, sim.control.counter, false, nothing)
    entry = RosterEntry(dev, device_id, required, handle)
    # Gated again, since a run may have opened while `claims` or `reads` ran.
    @lock plane.claimedby.lock begin
        _assert_lifecycle(sim, :attach!, ROSTER_LEGAL)
        reclaim!(plane, sim.model.executor, RosterEntry[plane.roster; entry])
        push!(plane.hazards, hazard)
        @atomic :release handle.abandoned = _old_task(plane, dev)
        plane.next_id += 1                 # a rejected attach consumes no id
    end
    if is_greedy(new_binding) && isempty(claim)
        # The entry's own cell holds the warning, which every status from the
        # first drain carries, and the logged line is presentation (§11.3,
        # §11.8, D-250).
        empty_claim = EmptyGreedyClaim(device = writer.who, binding = _typename(new_binding))
        report_cell!(writer.diag, empty_claim)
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

The handle [`attach!`](@ref) returned stays valid for reads and acts on no run from
here on (see [`DeviceHandle`](@ref)).

`detach!` is refused as `ServiceLifecycle` while `initialized` or `running`, and
once `errored`, as `attach!` is. A device not on the roster is refused as
`NotAttached`.
"""
function detach!(sim::Simulation, dev::AbstractDevice)
    plane = sim.data_plane
    @lock plane.claimedby.lock begin          # as `attach!` holds it
        _assert_lifecycle(sim, :detach!, ROSTER_LEGAL)
        slot = findfirst(e -> e.dev === dev, plane.roster)
        slot === nothing && refuse(NotAttached(device = _typename(dev),
                                               roster = [_who(e) for e in plane.roster]))
        handle = plane.roster[slot].handle
        reclaim!(plane, sim.model.executor, deleteat!(copy(plane.roster), slot))
        @atomic :release handle.detached = true   # D-244
    end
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
waits in its [staging cell](@ref g-staging-cell) and is applied at the start of
the next [step](@ref g-step) the loop advances. A call that opens a run drops it
silently. Under the `:replay` [input mode](@ref g-input-mode) that step discards
it, and a batch that lands during an advance after its last step's start is
discarded as that advance ends. Batches merge, the newest value winning per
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
    @lock plane.claimedby.lock stage_writes!(_harness_writer(plane), writes, plane.claimedby,
                                             sim.model.executor.act.layout)
    nothing
end

# Design: §10.3, §10.4, §11.3, §11.4, §11.5, §11.8, §12.6, §12.7, D-176, D-260,
# D-274, D-317, D-447, D-584.
# Cells drain in the writers' order, so the record reads the same way every time. Under
# a feed every cell is still tried, so nothing accumulates behind the replay.
"""
Apply each staged batch at the step's start, or discard it and apply the recording's
under a feed, and return whether a batch reached the table.
"""
function drain!(sim::Simulation)
    writers, run = sim.data_plane.writers, sim.run
    trc, feed, t = run.trace, run.feed, sim.model.executor.clock.t
    # ahead of every record, since a trace's records never pass its last drain (§11.5)
    run.last_drain = t
    wrote = false
    for (i, writer) in enumerate(writers)
        if feed !== nothing
            _discard_staged!(writer, t, false)
        elseif _take_batch!(writer, false)
            # the indices follow `_writer_schemas`' order
            _record_and_apply!(writer, trc, trc === nothing ? 0 : trc.inherited + i, t)
            wrote = true
        end
        _fold!(writer)
    end
    _fold!(last(writers), sim.model.step_diag)   # the model's own cell (§11.8, D-317)
    feed === nothing ? wrote : _apply_records!(feed, trc, t)
end

# Design: §11.4, §12.7.
"""Take `writer`'s pending batch as `_take_batch!` does and drop it, reporting its faces."""
function _discard_staged!(writer::Writer, t::Float64, waits::Bool)
    _take_batch!(writer, waits) &&
        report_cell!(writer.diag, ReplayDiscardedStaging(writer.faces[writer.taken.touched], t))
    nothing
end

# Design: §12.7, D-451, D-584.
# Callers run it after the tail's joins, which catches a device's exit path,
# and before the mode's flip, which detaches the feed.
"""
Drop the batches staged past a replaying advance's last drain, a stage in flight waited
out, and report them at the clock where it halted.
"""
function _discard_late_staging!(sim::Simulation)
    sim.run.feed === nothing && return nothing
    foreach(writer -> _discard_staged!(writer, sim.model.executor.clock.t, true), sim.data_plane.writers)
end

# Design: §9.8, §10.3, §11.2, §11.8, §12.3, D-193, D-230, D-317, D-540.
# The counter increments under its lock after the store of `latest`, so a waiter
# that sees the new count finds at least this boundary there.
"""Publish the settled boundary into a pooled snapshot, enter it in the log and wake the waiters."""
function publish!(sim::Simulation, pacer::Union{Nothing,Pacer} = nothing)
    plane, control, run = sim.data_plane, sim.control, sim.run
    snapshot = plane.pool[plane.next_pooled]
    snapshot.t, snapshot.boundary = sim.model.executor.clock.t, run.boundary
    snapshot.counter = control.counter + 1  # the loop is the counter's only writer, so no lock
    capture_table!(snapshot.table, sim.model.executor.table)
    snapshot.status = FrameworkStatus(_status!(snapshot.status.writers, sim),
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

# Design: §10.7, §11.2, §11.8, §12.2, D-540.
# The sticky status, not the lifecycle, tells a device with no task inside a
# run from one outside it, since `step!` holds `:running` with no task.
# `statuses` keeps the length the door gave it (see `_fill_pool!`).
"""Write `statuses`, a pooled snapshot's own, one record per writer in the drain's order, and return it."""
function _status!(statuses::Vector{WriterStatus}, sim::Simulation)
    taskless = (@atomic sim.control.stopped) ? :none : :done
    for (i, writer) in enumerate(sim.data_plane.writers)
        statuses[i] = _writer_status!(writer, taskless)
    end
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

# Design: §11.2, Appendix B, D-407, D-474, D-577.
"""
    Series

The [log](@ref g-log) gathered into columns, with the retained
[boundaries](@ref g-boundary)' stamps and one typed vector per labeled read.

[`series`](@ref) returns it, gathered over the log's retained boundaries,
oldest first. A series holds these fields. Each vector in it, every
column included, has one entry per retained boundary.

- `t`: the boundaries' times.
- `boundary`: their boundary ordinals.
- `columns`: a `NamedTuple` keyed as the [read set](@ref g-read-set) labels its
  entries, each column a plain vector of the entry's leaf type.

Each column also reads as a property under its label, the same vector
`columns` holds under it. `propertynames` lists the three fields first, then
the labels.

A series is called at a time, as in `flight(60.0).h`, and returns a `NamedTuple`
of the labeled values that held then, those of the last retained boundary at or
before that time. Where two boundaries share a time, as at a
[localized](@ref g-localized) event, it returns the later one's, after the
event. A time outside the series is refused as `ArgumentInvalid`. Two series are
equal where their three fields are.
"""
struct Series{NT<:NamedTuple}
    t::Vector{Float64}
    boundary::Vector{Int}
    columns::NT
end

"""The three fields of `Series`, which `series` refuses as labels."""
const _SERIES_FIELDS = (:t, :boundary, :columns)

# Design: D-474.
function Base.getproperty(x::Series, name::Symbol)
    name in _SERIES_FIELDS && return getfield(x, name)
    getfield(getfield(x, :columns), name)
end
Base.propertynames(x::Series) = (_SERIES_FIELDS..., keys(getfield(x, :columns))...)

Base.:(==)(a::Series, b::Series) =
    a.t == b.t && a.boundary == b.boundary && a.columns == b.columns
Base.isequal(a::Series, b::Series) =
    isequal(a.t, b.t) && isequal(a.boundary, b.boundary) && isequal(a.columns, b.columns)
Base.hash(x::Series, seed::UInt) = hash(x.columns, hash(x.boundary, hash(x.t, seed)))

# Rounded to `Float64` first, as the stamps are the floats nearest their exact
# instants, so `1//10` finds the boundary at 0.1.
function (log_series::Series)(t::Real)
    stamps, instant = log_series.t, Float64(t)
    span = isempty(stamps) ? nothing : (first(stamps), last(stamps))
    span !== nothing && first(span) ≤ instant ≤ last(span) || _refuse_instant(t, span)
    row = searchsortedlast(stamps, instant)
    map(column -> column[row], log_series.columns)
end

@noinline _refuse_instant(@nospecialize(t), span) =
    refuse(ArgumentInvalid(call = :Series, reason = :range, argument = :t, value = t,
        related = span, text = "a series was called at t = $(repr(t)), and " *
        (span === nothing ? "it holds no boundary" :
         "its boundaries run from t = $(first(span)) to $(last(span))") * " (§11.2)"))

# Design: §11.2, §11.3, §14.4, D-406, D-407, D-474.
# The labels never reach a compiled body, so a new label set costs no
# compilation, and only a new leaf type or chain does.
"""
    series(sim::Simulation, read_set::Reads) -> Series

Gather the [signals](@ref g-signal) of the [log](@ref g-log)'s retained
[boundaries](@ref g-boundary) into one typed column per entry of a
[read set](@ref g-read-set).

The read set comes from [`reads`](@ref), or [mounted](@ref g-mounting) under a
prefix with [`at`](@ref). It resolves against the build, and each entry is
gathered over the retained boundaries, oldest first, into a plain vector of the
entry's type. The returned [`Series`](@ref) holds the boundaries' `t`
and `boundary` beside `columns`, a `NamedTuple` keyed as the read set labels its
entries. Before anything is published the columns are empty, typed all the same.

`series` is refused as `ServiceLifecycle` while `running`, and as
`ArgumentInvalid` with the reason `:disabled` under the opening call's
`log_signals = false`. Under a read set given to `log_signals`, the log keeps
the whole [cell](@ref g-cell) of each of its entries, and `series` answers any
read whose cell it keeps, at any leaf and under any label. Every other read is refused as
`ReadResolution` with the reason `:not_logged`, collected into one throw. A
bare `NamedTuple` of [selectors](@ref g-selector) or a whole
[tap set](@ref g-taps) in place of a read set is refused as `ReadSetMisuse`,
and so is a read labeled `t`, `boundary` or `columns`, the names of
the series' own fields. A selector or mount whose path names no
[component](@ref g-component) is refused as `PathResolution`, and any other
selector that does not resolve as `ReadResolution`.
"""
function series(sim::Simulation, read_set::Reads)
    # a label the series' fields already take could not read as a property
    # (D-474); refused before the lifecycle, as the bare NamedTuple is
    for label in read_set.labels
        label in _SERIES_FIELDS && refuse(ReadSetMisuse(observed = ReadSelector,
            reason = :reserved_label, label = label, text =
            "the read labeled `$label` takes the name of a `Series` field — `t`, " *
            "`boundary` and `columns` are the series' own, so `series` refuses them as labels; " *
            "label the read otherwise (§11.2)"))
    end
    _assert_lifecycle(sim, :series, READER_LEGAL)
    run_log = sim.run.log
    run_log.signals || refuse(ArgumentInvalid(call = :series, reason = :disabled, text =
        "the run was opened with `log_signals = false`, so its log keeps no signal — " *
        "pass `true` or a read set to the call that opens the run, or replay its " *
        "trace under one (§11.2)"))
    reader = _compile_reads(read_set, sim.model.deployment.build, Float64; source = :table)
    entries = _logged_entries(run_log, read_set, reader.entries)
    slots = _retained_slots(run_log)
    stamps = LogStamp[_stamp_at(run_log, slot) for slot in slots]
    columns = Any[_column(run_log, slots, entry) for entry in entries]
    Series([stamp.t for stamp in stamps], [stamp.boundary for stamp in stamps],
           _labeled_values(read_set.labels, columns))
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
    refuse_any(diags)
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

# Design: §11.2, §11.8, D-577.
"""
    StatusSeries

The [log](@ref g-log)'s [framework status](@ref g-framework-status), one record
per retained [boundary](@ref g-boundary), beside the boundaries' stamps.

[`status_series`](@ref) returns it, oldest first. A status series holds these
fields, each a vector with one entry per retained boundary.

- `t`, `boundary`: the stamps, as in a [`Series`](@ref).
- `status`: the `FrameworkStatus` published at the boundary, with one
  [`WriterStatus`](@ref) per writer in `status.writers` and the pacer's record
  in `status.pacer`.
"""
struct StatusSeries
    t::Vector{Float64}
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
    _assert_lifecycle(sim, :status_series, READER_LEGAL)
    run_log = sim.run.log
    run_log.status || refuse(ArgumentInvalid(call = :status_series, reason = :disabled, text =
        "the run was opened with `log_status = false`, so its log keeps no framework " *
        "status — the latest status is `latest(sim).status`, and a replay under " *
        "`log_status = true` recovers the rest (§11.2, §11.8)"))
    slots = _retained_slots(run_log)
    stamps = LogStamp[_stamp_at(run_log, slot) for slot in slots]
    StatusSeries([stamp.t for stamp in stamps], [stamp.boundary for stamp in stamps],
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
reverse. The value is detached from the run, so later [steps](@ref g-step) never
reach it.

The run keeps its trace in a compact form of its own. Each call builds a new
`Trace` from it and allocates every record anew, so its cost follows the run's
length.

`trace` is refused as `ServiceLifecycle` while the simulation is `running`, as
[`series`](@ref) is, and while it is `built`. A simulation is
`built` before [`init!`](@ref) or another call that opens a run, and after an
`init!` whose [boundary zero](@ref g-boundary-zero) threw. Under the opening
call's `trace = false` it is refused as `ArgumentInvalid`.
"""
function trace(sim::Simulation)
    _assert_lifecycle(sim, :trace, RECORDED_LEGAL)
    trc = sim.run.trace
    trc === nothing &&        # §11.5's kill switch, which rides on the run's trace (D-260)
        refuse(ArgumentInvalid(call = :trace, reason = :disabled, text =
            "this simulation was initialized with `trace = false`, so there is no " *
            "recording to hand back — the switch is §11.5's plain kill switch for the " *
            "memory-constrained marathon session, the door's keyword (D-029, D-261)"))
    # a run of no step keeps the drain that its header has seen
    last_drain = sim.model.steps == 0 ? nothing : sim.run.last_drain
    Trace(_detach(trc.header), copy(trc.schemas),
          _decoded_batches(trc, sim.model.executor.act.layout), copy(trc.end_times), last_drain,
          _published(sim).t)
end

# The table's reads on the simulation, each forwarded to its model (model.jl, D-317).

# Design: §7.3, §11.3, §14.4, Appendix B, D-317, D-440, D-488.
signal(sim::Simulation, path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    (_assert_lifecycle(sim, :signal, READER_LEGAL); signal(sim.model, path, leaf))
state(sim::Simulation, path::AbstractString) =
    (_assert_lifecycle(sim, :state, READER_LEGAL); state(sim.model, path))
gather(sim::Simulation, @nospecialize(read)) =
    (_assert_lifecycle(sim, :gather, READER_LEGAL); gather(sim.model, read))
modes(sim::Simulation, path::AbstractString) =
    (_assert_lifecycle(sim, :modes, READER_LEGAL); modes(sim.model, path))
