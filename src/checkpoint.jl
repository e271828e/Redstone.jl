# The checkpoint (§12.6, D-274, D-319), a model's state as one value and that
# state beside what belongs to its run. This file holds the two values, the
# restore into an executor and what a restore compares. model.jl holds the one
# read and the model's restore doors, and sim.jl the simulation's.

# Design: §10.2, §12.6, D-038, D-273, D-274, D-319, D-429, D-452, D-581.
"""
    ModelState{T}

A `Model{T}`'s state at a settled [boundary](@ref g-boundary) as one value.

[`checkpoint`](@ref) takes it from a [`Model`](@ref), and [`restore!`](@ref)
puts it back, into a model or, at `Float64`, into a [`Simulation`](@ref). Its
fields hold the state.

- `x`: the flat state [buffer](@ref g-buffer).
- `s` and `m`: each [component](@ref g-component)'s discrete state and modes,
  `nothing` where the component has none.
- `table`: the whole [signal table](@ref g-signal-table), every
  [cell](@ref g-cell) buffer copied.
- `prior`: the event [priors](@ref g-prior).
- `stepper`: what the integration method carries from one [step](@ref g-step) to
  the next, such as its next step's length, and `nothing` for a method that
  carries nothing, `RK4()` and `Heun()` among them.
- `t` and `t₀`: the clock's time and origin, the origin exact.
- `deployment`: the [`Deployment`](@ref), compared as a value on restore, and
  through it the build, whose [fingerprint](@ref g-fingerprint) is compared with
  the target's.

The boundary ordinal, the `land_at` instants and the time of the last
[drain](@ref g-drain) belong to a run, so a [`Checkpoint`](@ref) carries them
beside the state.

Under [`BS3`](@ref), [`DP5`](@ref) and [`Rodas5P`](@ref), `stepper` is the
proposal and the controller's memory, two `Float64`s.

`t` is as the clock writes it. A [due](@ref g-due) instant and a fixed-step
method's step end are the floats nearest their exact instants, so a typed
decimal matches them from an exact origin.

A model's state is not a [condition](@ref g-condition). It holds the
[root inputs](@ref g-root-input) as values, never as the condition that set
them. It enters no condition expression and yields none. To write a condition
onto a model at rest, use [`overlay!`](@ref).

`==` compares identity, on a state and on its `table` field, so compare `x`,
`s`, `m`, `prior` and `stepper` by value and the table block by block.
"""
struct ModelState{T}
    x::Vector{T}                     # the flat buffer
    s::Vector{Any}                   # per component: the store value, or nothing
    m::Vector{Any}                   # likewise for the mode stores
    table::SignalTable               # the signal table, every block copied
    prior::Vector{Bool}              # the guard priors
    stepper::Any                     # the stepper's carried state (§10.2), immutable
    t::T                             # the clock's time
    t₀::Rational{Int}                # the clock's origin, exact (D-457)
    deployment::Deployment           # compared as a value at restore, and its build's layout (§12.7)
end

# Design: §12.6, D-274, D-319, D-579, D-581, D-584.
"""
    Checkpoint

A `Float64` model's state, beside its run's [boundary](@ref g-boundary)
ordinal, `land_at` instants and last [drain](@ref g-drain).

`checkpoint(sim)` returns it, and a [trace's header](@ref g-trace-header) holds
one. [`restore!`](@ref) and [`replay!`](@ref) put it back. The state is always
`Float64`, since a simulation runs only a `Model{Float64}`.

A [checkpoint](@ref g-checkpoint) holds these fields.

- `state`: the model's state, a `Float64` [`ModelState`](@ref).
- `boundary`: the ordinal the run's next boundary takes.
- `land_at`: the instants no [step](@ref g-step) of the run crosses, sorted.
- `last_drain`: the time of the last drain whose inputs the state has seen, or
  `nothing` where none is known, as before a run's first step and in a run
  opened from a bare `ModelState`.

A [replay](@ref g-replay) from the checkpoint skips the recorded
[batches](@ref g-batch) up to `last_drain`.
"""
struct Checkpoint
    state::ModelState{Float64}       # the model's state
    boundary::Int                    # the run's counter (D-317)
    land_at::Vector{Float64}         # a copy of the run's
    last_drain::Union{Nothing,Float64}   # the run's
end

"""The values in `executor`'s discrete and mode stores, `nothing` where a component has none."""
_held_values(executor::Executor) =
    map(stores -> Any[store === nothing ? nothing : store[] for store in stores],
        (executor.sstores, executor.mstores))

# A store's type is the same at every activation (build.jl's `declarations`,
# `_mstores`), so the values may come from an executor at another.
"""Write the values `s` and `m`, as `_held_values` gives them, into `executor`'s stores."""
function _write_stores!(executor::Executor, (s, m))
    for (stores, stored) in ((executor.sstores, s), (executor.mstores, m)), ci in eachindex(stores)
        stores[ci] === nothing || (stores[ci][] = stored[ci])
    end
end

# Design: D-317, D-534.
# The `Model`'s method restores the stepper, since a scratch has none.
"""
Copy `model_state` into `executor`, publishing nothing and leaving the position and
the run's counter to the caller.
"""
function _restore_state!(executor::Executor{T}, model_state::ModelState{T}) where {T}
    copyto!(executor.xbuf, model_state.x)
    _write_stores!(executor, (model_state.s, model_state.m))
    capture_table!(executor.table, model_state.table)
    copyto!(executor.events.prior, model_state.prior)
    # `last` equals the priors at rest, so both come from `prior`
    copyto!(executor.events.last, model_state.prior)
    clock = executor.clock
    # the state's origin on its own grid, which its door checked (D-457)
    _set_origin!(clock, model_state.t₀, model_state.deployment)
    clock.t = model_state.t
    nothing
end

# Design: §12.7.
# Every field the caller may still write is copied, so a new such field of
# `ModelState` is copied here too.
"""
A copy for a trace to inherit, its buffers, stores, table and priors copied and
the rest shared.
"""
_detach(model_state::ModelState{T}) where {T} =
    ModelState{T}(copy(model_state.x), copy(model_state.s), copy(model_state.m),
                  capture_table(model_state.table), copy(model_state.prior),
                  model_state.stepper, model_state.t, model_state.t₀,
                  model_state.deployment)
_detach(cp::Checkpoint) = Checkpoint(_detach(cp.state), cp.boundary, copy(cp.land_at), cp.last_drain)

# Design: §12.7.
"""Collect into `diags` a `CheckpointMismatch` when `expected` and `found` differ."""
_compare!(diags::Vector{Diagnostic}, what::Symbol, path::String, name::Union{Nothing,Symbol},
          expected, found) =
    invokelatest(==, expected, found)::Bool ? nothing :      # (see `_as_type`)
    push!(diags, CheckpointMismatch(; what, path, name, expected, found))

# Design: §11.5, §12.6, §12.7, D-274.
# It compares all that a restore copies by position: the flat `x`, the stores,
# the table and the priors. The per-component types compare by index, which
# names the same component only where the path lists agree.
"""
Collect into `diags` each difference between the build `model_state` was taken
from and `build`, the one `executor` was compiled from.
"""
function _check_layout!(diags::Vector{Diagnostic}, executor::Executor{T}, build::Build,
                        model_state::ModelState{T}) where {T}
    recorded_build = model_state.deployment.build
    recorded, target = activation(recorded_build, T), executor.act
    component_paths(each) = String[entry.path for entry in each.structure.components]
    faces(act) = Symbol[face for (face, _) in act.layout.root_inputs]
    # every table has the common leaf types' blocks, empty ones too
    sizes(act) = filter(size -> last(size) > 0, act.layout.sizes)
    held(value) = value === nothing ? nothing : typeof(value)
    recorded_paths, paths = component_paths(recorded_build), component_paths(build)
    _compare!(diags, :layout, "", :sizes, sizes(recorded), sizes(target))
    _compare!(diags, :layout, "", :paths, recorded_paths, paths)
    _compare!(diags, :root_input, "", nothing, faces(recorded), faces(target))
    recorded_paths == paths || return nothing
    for (ci, path) in enumerate(paths)
        # the `x` type fixes the block's width and what each position holds
        _compare!(diags, :layout, path, :x, held(recorded.decls[ci].x), held(target.decls[ci].x))
        _compare!(diags, :layout, path, :s, held(model_state.s[ci]), _store_type(executor.sstores[ci]))
        _compare!(diags, :layout, path, :m, held(model_state.m[ci]), _store_type(executor.mstores[ci]))
    end
    recorded.layout.addr == target.layout.addr ||
        _check_addresses!(diags, recorded.layout, target.layout)
    # the priors compile at the nominal activation alone (§9.4)
    T === Float64 && _compare!(diags, :layout, "", :events, _event_names(recorded_build),
                               _event_names(build))
    nothing
end
_store_type(store) = store === nothing ? nothing : eltype(store)

# Offsets are compared only once every key's presence and type agree. A cell
# more or less shifts every later offset of its type, and the ports behind it
# are not at fault.
"""
Collect into `diags` one `CheckpointMismatch` per table address that differs
between the `recorded` and `target` layouts.
"""
function _check_addresses!(diags::Vector{Diagnostic}, recorded::Layout, target::Layout)
    places(layout) = Dict{Tuple{String,Symbol},Any}(key => (_port_type(addr), addr.offsets)
                                                    for (key, addr) in layout.addr)
    recorded_addrs, target_addrs = places(recorded), places(target)
    port_keys = sort!(collect(union(keys(recorded_addrs), keys(target_addrs))))
    reported = length(diags)
    for differs in (((a, b) -> a === nothing || b === nothing || a[1] !== b[1]), !==)
        for key in port_keys
            expected, found = get(recorded_addrs, key, nothing), get(target_addrs, key, nothing)
            differs(expected, found) &&
                push!(diags, CheckpointMismatch(what = :port, path = first(key), name = last(key),
                                                expected = expected, found = found))
        end
        length(diags) > reported && break
    end
    nothing
end

# Design: §12.7, Appendix C, D-442, D-449, D-462, D-590.
# The walk covers exactly what `Deployment`'s and `Schedule`'s `==` compare, so
# a refusal is never silent. `CheckpointMismatch`'s message spells the
# parameters' count, "ten".
"""Collect into `diags` what `==` refused between two deployments, named field by field."""
function _walk_deployment!(diags::Vector{Diagnostic}, recorded::Deployment,
                           target::Deployment)
    for name in (:h_max, :Δt_base, :h_min, :h_max_start, :algorithm, :localization_reltol,
                 :localization_abstol, :localization_budget, :firing_budget, :attempt_budget)
        recorded_value, target_value = getfield(recorded, name), getfield(target, name)
        reported = length(diags)
        if name === :algorithm && typeof(recorded_value) === typeof(target_value)
            for field in fieldnames(typeof(recorded_value))
                _compare!(diags, :deployment, "", Symbol("algorithm.", field),
                          getfield(recorded_value, field), getfield(target_value, field))
            end
        end
        # a token of another type, or one whose fields all compare equal
        length(diags) == reported &&
            _compare!(diags, :deployment, "", name, recorded_value, target_value)
    end
    recorded_schedule, target_schedule = recorded.schedule, target.schedule
    # a differing path list is reported whole, since rows past the first
    # difference name different components
    if [r.path for r in recorded_schedule.rows] == [r.path for r in target_schedule.rows]
        for (recorded_row, target_row) in zip(recorded_schedule.rows, target_schedule.rows),
            column in (:anchor, :D, :Φ, :Δt, :rates)
            _compare!(diags, :schedule, recorded_row.path, column, getfield(recorded_row, column),
                      getfield(target_row, column))
        end
    else
        _compare!(diags, :schedule, "", nothing, [r.path for r in recorded_schedule.rows],
                  [r.path for r in target_schedule.rows])
    end
    if [(scope.path, scope.key) for scope in recorded_schedule.scopes] ==
       [(scope.path, scope.key) for scope in target_schedule.scopes]
        for (recorded_scope, target_scope) in
                zip(recorded_schedule.scopes, target_schedule.scopes),
            column in (:anchor, :D, :Φ)
            _compare!(diags, :scope, recorded_scope.path, column,
                      getfield(recorded_scope, column), getfield(target_scope, column))
        end
    else
        _compare!(diags, :scope, "", nothing,
                  [string(scope.path, ':', scope.key) for scope in recorded_schedule.scopes],
                  [string(scope.path, ':', scope.key) for scope in target_schedule.scopes])
    end
    nothing
end
