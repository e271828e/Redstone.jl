# The checkpoint (§12.6, D-274, D-319): a model's state as one value, and that
# state beside the run's two counters, the value `checkpoint(sim)` returns and
# `init!` takes for the trace header, put back by `restore!` and `replay!`. This
# file holds the two values and the restore into an executor. The model-level
# functions, the fingerprint, the one read, the fingerprint check and the
# model's restore doors, live in model.jl; the simulation's doors live in
# sim.jl, beside the loop.

"""
The structural fingerprint (§11.5, §12.7): the layout's cell sizes, the root
input-face list, the flat's component paths, each component's `x`, `s` and `m`
store types, every address of the table, `(path, name) => (type, offsets)`
sorted by key, and the events in the priors' order, `(path, name)` each. A
checkpoint carries it, and a restore compares it against the target's: the
restore copies `x`, the table and the priors by position, and the store types,
the addresses and the events are what make the positions mean the same thing.
"""
struct Fingerprint
    sizes::Vector{Pair{DataType,Int}}
    root_faces::Vector{Symbol}
    paths::Vector{String}
    xtypes::Vector{Any}
    stypes::Vector{Any}
    mtypes::Vector{Any}
    addrs::Vector{Pair{Tuple{String,Symbol},Tuple{Any,Tuple}}}
    events::Vector{Tuple{String,Symbol}}
end

# Design: §10.2, §12.6, D-038, D-273, D-274, D-319, D-429, D-452.
# The priors are the one event register that crosses a boundary: `last` equals
# them at rest. The stepper's carried state is the value `checkpoint_stepper`
# returns, immutable, `nothing` for a method that carries none, so it is typed
# by no backend. What every frame rewrites before reading it, the derivative
# buffer, the arrival pair and the localization samples, stays out.
"""
    ModelState{T}

A `Model{T}`'s state at the start of a [frame](@ref g-frame) as one value.

[`checkpoint`](@ref) takes it from a [`Model`](@ref), and [`restore!`](@ref)
puts it back, into a model or, at `Float64`, into a [`Simulation`](@ref). Its
fields hold the state.

- `x`: the flat state [buffer](@ref g-buffer).
- `s` and `m`: each [component](@ref g-component)'s discrete state and modes,
  `nothing` where the component has none.
- `table`: the whole [signal table](@ref g-signal-table), every
  [cell](@ref g-cell) buffer copied.
- `prior`: the event [priors](@ref g-prior).
- `stepper`: what the integration method carries from one step to the next,
  such as its next step's length, and `nothing` for a method that carries
  nothing, `RK4()` and `Heun()` among them. Under [`BS3`](@ref) it is the
  proposal and the controller's memory, two `Float64`s.
- `t` and `t₀`: the clock's time and origin, the origin exact.
- `deployment`: the [`Deployment`](@ref), compared as a value on restore.
- `layout`: the [fingerprint](@ref g-fingerprint), compared against the target's
  on restore.

The frame index and the [boundary](@ref g-boundary) ordinal belong to a run, so
a [`Checkpoint`](@ref) carries them beside the state.

`t` is the float nearest `t₀ + k·Δt_frame`, as the clock writes it, so a
typed decimal on the frame grid matches it from an exact origin.

A model's state is not a [condition](@ref g-condition). It holds the
[root inputs](@ref g-root-input) as values, never as the condition that set
them. It enters no condition expression and yields none. To write a condition
onto a model at rest, use [`overlay!`](@ref).

`==` compares identity, on a state and on its `table` and `layout` fields, so
compare `x`, `s`, `m`, `prior` and `stepper` by value and the table buffer by
buffer.
"""
struct ModelState{T}
    x::Vector{T}                     # the flat buffer
    s::Vector{Any}                   # per component: the store value, or nothing
    m::Vector{Any}                   # likewise for the mode stores
    table::StoreBundle               # the signal table, every cell buffer copied
    prior::Vector{Bool}              # the guard priors
    stepper::Any                     # the stepper's carried state (§10.2), immutable
    t::T                             # the clock's time
    t₀::Rational{Int}                # the clock's origin, exact (D-457)
    deployment::Deployment           # compared as a value at restore (§12.7)
    layout::Fingerprint              # compared against the `Build`
end

# Design: §12.6, D-274, D-319.
# It has no scalar parameter, because a cursor belongs to a trajectory and only
# a nominal model has one. Only a simulation's model has a run.
"""
    Checkpoint

A `Float64` model's state at the start of a [frame](@ref g-frame), beside the
run's frame index and [boundary](@ref g-boundary) ordinal.

`checkpoint(sim)` returns it, and a [trace's header](@ref g-trace-header) holds
one. [`restore!`](@ref) and [`replay!`](@ref) put it back. The state is always
`Float64`, since a simulation runs only a `Model{Float64}`.

A [checkpoint](@ref g-checkpoint) holds these fields.

- `state`: the model's state, a `Float64` [`ModelState`](@ref).
- `frame`: the run's frame index.
- `boundary`: the run's boundary ordinal.
"""
struct Checkpoint
    state::ModelState{Float64}       # the model's state
    frame::Int                       # the run's two counters (D-317)
    boundary::Int
end

# The inverse: every field copied back into the executor, the clock's `t` and
# `t₀` written as the state has them, and the stepper's carried state handed
# back, with no discontinuity notice, so the next step proposes what the
# original's did (D-452). The counters are the run's, which the door opens from
# the checkpoint (D-317). Nothing is published here and nothing runs, so a
# caller that publishes owns the ordinal.
function _restore_state!(exec::Executor{T}, model_state::ModelState{T}) where {T}
    copyto!(exec.xbuf, model_state.x)
    _restore_stores!(exec, model_state)
    foreach((cell_store, saved) -> copyto!(cell_store.buffer, saved.buffer),
            values(exec.store.stores), values(model_state.table.stores))
    copyto!(exec.events.prior, model_state.prior)
    copyto!(exec.events.last, model_state.prior)
    clock = exec.clock
    # the state's origin on its own lattice, which its door checked (D-457)
    _set_origin!(clock, model_state.t₀, model_state.deployment.lattice.unit)
    clock.t = model_state.t
    restore_stepper!(exec.stepper, model_state.stepper)
    nothing
end

# The `s` and `m` stores by value. A store's type is the same at every
# activation (build.jl's `declarations`, `_mstores`), so `linearize`'s seeded
# scratch takes this write as it is.
function _restore_stores!(exec::Executor, model_state::ModelState)
    for ci in eachindex(model_state.s)
        model_state.s[ci] === nothing || (exec.sstores[ci][] = model_state.s[ci])
    end
    for ci in eachindex(model_state.m)
        model_state.m[ci] === nothing || (exec.mstores[ci][] = model_state.m[ci])
    end
    nothing
end

# A state for the trace that inherits it (§12.7): every mutable field copied, so
# nothing the caller still holds is reachable from the new trace. The
# `Deployment`, the fingerprint and the stepper's carried state are immutable
# and ride as they are.
_detach(model_state::ModelState{T}) where {T} =
    ModelState{T}(copy(model_state.x), copy(model_state.s), copy(model_state.m),
                  capture_stores(model_state.table), copy(model_state.prior),
                  model_state.stepper, model_state.t, model_state.t₀,
                  model_state.deployment, model_state.layout)
_detach(cp::Checkpoint) = Checkpoint(_detach(cp.state), cp.frame, cp.boundary)

# The table's addresses key by key, each named `port.<name>` at its path, with
# `nothing` for a side that lacks the key: first the cells present and their
# types, then, only where those all agree, the offsets. A cell more or less
# shifts every later offset of its type, and the ports behind it are not at fault.
function _check_addresses!(diags::Vector{Diagnostic}, recorded, target)
    recorded_addrs, target_addrs = Dict(recorded), Dict(target)
    port_keys = sort!(collect(union(keys(recorded_addrs), keys(target_addrs))))
    reported = length(diags)
    for differs in (((a, b) -> a === nothing || b === nothing || a[1] != b[1]), !=)
        for key in port_keys
            expected, found = get(recorded_addrs, key, nothing), get(target_addrs, key, nothing)
            differs(expected, found) &&
                push!(diags, CheckpointMismatch(what = :store, path = first(key),
                                                name = Symbol("port.", last(key)),
                                                expected = expected, found = found))
        end
        length(diags) > reported && break
    end
    nothing
end

# The deployment's mismatch, named for `_check_checkpoint!` (model.jl) and
# replay's entry pass (trace.jl, §12.7): one `==` decides, and the walk below
# says what it refused.
_deployment_diff!(diags::Vector{Diagnostic}, path::String, name::Symbol, expected, found) =
    expected == found ? nothing :
    push!(diags, CheckpointMismatch(what = :deployment, path = path, name = name,
                                    expected = expected, found = found))

# What the `==` above refused, named (§12.7, Appendix C): the nine
# trajectory-determining parameters by name, the bound resolved (D-449), the
# algorithm compared as one value and named field by field where both tokens
# are of one type, `algorithm.reltol` for a tolerance, and whole otherwise
# (D-442, D-462), then the schedule, which the value
# covers with every column — the anchor and the rates included, so a rate
# re-declared through a different anchor at the same tick table is a different
# deployment. The walk covers exactly what `Deployment`'s and `Schedule`'s `==`
# compare, so a refusal is never silent. diagnostics.jl's
# `_checkpoint_deployment` spells this count, "nine", in its message.
function _walk_deployment!(diags::Vector{Diagnostic}, recorded::Deployment,
                           target::Deployment)
    for name in (:Δt_base, :Δt_frame, :h_max, :h_min, :algorithm, :localization_tol,
                 :localization_budget, :firing_budget, :attempt_budget)
        recorded_value, target_value = getfield(recorded, name), getfield(target, name)
        reported = length(diags)
        if name === :algorithm && typeof(recorded_value) === typeof(target_value)
            for field in fieldnames(typeof(recorded_value))
                _deployment_diff!(diags, "", Symbol("algorithm.", field),
                                  getfield(recorded_value, field), getfield(target_value, field))
            end
        end
        # a token of another type, or one whose fields all compare equal
        length(diags) == reported && _deployment_diff!(diags, "", name, recorded_value, target_value)
    end
    recorded_schedule, target_schedule = recorded.schedule, target.schedule
    # the rows, identified by path: a differing row count or path list is the
    # whole list, since rows past the first difference name different components
    if [r.path for r in recorded_schedule.rows] == [r.path for r in target_schedule.rows]
        for (recorded_row, target_row) in zip(recorded_schedule.rows, target_schedule.rows),
            column in (:anchor, :D, :Φ, :Δt, :rates)
            _deployment_diff!(diags, recorded_row.path, column, getfield(recorded_row, column),
                              getfield(target_row, column))
        end
    else
        _deployment_diff!(diags, "", :schedule, [r.path for r in recorded_schedule.rows],
                          [r.path for r in target_schedule.rows])
    end
    if [(scope.path, scope.key) for scope in recorded_schedule.scopes] ==
       [(scope.path, scope.key) for scope in target_schedule.scopes]
        for (recorded_scope, target_scope) in
                zip(recorded_schedule.scopes, target_schedule.scopes),
            column in (:anchor, :D, :Φ)
            _deployment_diff!(diags, recorded_scope.path, Symbol("scope.", column),
                              getfield(recorded_scope, column), getfield(target_scope, column))
        end
    else
        _deployment_diff!(diags, "", Symbol("scope.key"),
                          [string(scope.path, ':', scope.key)
                           for scope in recorded_schedule.scopes],
                          [string(scope.path, ':', scope.key) for scope in target_schedule.scopes])
    end
    nothing
end
