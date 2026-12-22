# The model layer (§9.2, §12.6, D-317): a deployment materialized at one
# scalar, and what is done to it with no simulation around it. It holds the
# frame's hooks, the doors, evaluation, the boundaries, the stepper seam's
# framework side, the reads, the `StepError` constructor and the checkpoint's
# model half. Every write of a model's `consistent` lives here, in the doors and
# in `_hosted`, which frame.jl, trim.jl and linearize.jl call too.

# Design: §9.1, §9.2, §9.4, §9.5, §9.7, §11.8, §12.1, §12.6, §14.3, Appendix C,
# D-254, D-256, D-317, D-318, D-320, D-527, D-534.
"""
    Model(deployment::Deployment, ::Type{T} = Float64; chunk_size = 16) -> Model{T}
    Model(build::Build, ::Type{T} = Float64; Δt_frame, Δt_base = nothing,
          h_max = nothing, h_min = nothing, algorithm = RK4(), firing_budget = 4,
          localization_tol = 1e-6, localization_budget = 8, attempt_budget = 7,
          chunk_size = 16) -> Model{T}
    Model(root::AbstractComponent, ::Type{T} = Float64; Δt_frame,
          Δt_base = nothing, h_max = nothing, h_min = nothing, algorithm = RK4(),
          firing_budget = 4, localization_tol = 1e-6, localization_budget = 8,
          attempt_budget = 7, chunk_size = 16) -> Model{T}

A deployment materialized at one scalar type, ready to be written, evaluated and
stepped.

`T` is `Float64` or a concrete `ForwardDiff.Dual` over `Float64`, nested or not,
into which a `Float64` embeds exactly. Any other `T` is refused as
`ArgumentInvalid` with reason `:scalar`, before the model compiles anything.

A model carries the [`Deployment`](@ref) and the [executor](@ref g-executor)
built from it at `T`, with its [buffers](@ref g-buffer). It runs nothing in real
time, talks to no [device](@ref g-device) and records nothing. A
[`Simulation`](@ref) does that around a `Model{Float64}`. One deployment backs
many models, and each model owns its buffers alone.

`Model(build; kw...)` is
`Model(Deployment(build; grid keywords...), T; chunk_size)`, and
`Model(root; kw...)` calls [`build`](@ref) first. The grid, algorithm and event
keywords are `Deployment`'s, documented and refused as `DeploymentInvalid`
there. [`Δt_frame`](@ref g-dt_frame) is required, as for [`Deployment`](@ref). A
`chunk_size` that is not an integer of at least 1 is refused as
`ArgumentInvalid`.

A model holds eight values, each a field.

- `deployment`: the deployment it materializes, and through it the build.
- `exec`: the executor this model owns, with its buffers.
- `stepper`: the integration method bound from the deployment's algorithm, with
  its own working buffers.
- `consistent`: whether the [stores](@ref g-store) hold a settled
  [boundary](@ref g-boundary).
- `claimed`: whether a `Simulation` has taken the model.
- `frame_diag`: the [frame](@ref g-frame)'s own
  [diagnostic cell](@ref g-diagnostic-cell), where the
  [chattering](@ref g-chattering), [firing-budget](@ref g-firing-budget) and
  `StepFloor` reports go.
- `fresh`: whether the stage the integrator evaluates next may read the table
  the last [boundary](@ref g-boundary) left. Only the frame loop sets it, and
  that stage clears it.
- `floor_reported`: whether the frame has filed its one `StepFloor` report.
  The frame loop clears it at the start of each frame.

`consistent` is `false` until [boundary zero](@ref g-boundary-zero) completes,
and `true` once it has completed, a state has been restored or an overlay has
settled. Any throw inside the model's code makes it `false` again, whether in a
[frame](@ref g-frame), `init!`'s boundary zero, `overlay!`'s settling or a
restore, an `InterruptException` included. Only the model's own calls write it.

`claimed` is set once a `Simulation` takes the model and is never cleared. A
simulation owns its model and never shares it. The model's own calls that write,
such as [`init!`](@ref), [`frame!`](@ref), [`restore!`](@ref),
[`overlay!`](@ref) and [`trim!`](@ref), refuse a claimed model as
`ArgumentInvalid`.

# Keywords

- `chunk_size`: the executor's unroll width, an integer of at least 1, which
  never changes the trajectory.

See also [`Deployment`](@ref), [`Simulation`](@ref), [`init!`](@ref),
[`frame!`](@ref).
"""
mutable struct Model{T,E,S}
    const deployment::Deployment
    const exec::E
    const stepper::S   # the seam's backend (§10.2), `nothing` on a service's scratch
    @atomic consistent::Bool
    @atomic claimed::Bool
    const frame_diag::DiagCell
    fresh::Bool   # the next stage's table is the last boundary's (§10.3, D-447)
    floor_reported::Bool   # the frame's `StepFloor` report is filed (§10.2, D-460)
end

# Design: D-320.
_embeds_float64(::Type{Float64}) = true  # COV_EXCL_LINE
_embeds_float64(::Type{ForwardDiff.Dual{Tag,V,N}}) where {Tag,V,N} = _embeds_float64(V)
_embeds_float64(::Type) = false  # COV_EXCL_LINE

# Design: Appendix C, D-256, D-534.
function Model(deployment::Deployment, ::Type{T} = Float64; chunk_size = 16) where {T}
    _embeds_float64(T) || throw(DiagnosticError(
        ArgumentInvalid(call = :Model, reason = :scalar, argument = :T, value = T)))
    diags = Diagnostic[]
    chunk_size isa Integer && chunk_size ≥ 1 ||
        push!(diags, ArgumentInvalid(call = :Model, reason = :range,
                                     argument = :chunk_size, value = chunk_size))
    isempty(diags) || throw(DiagnosticError(diags))
    _materialize(deployment, T, Int(chunk_size), deployment.algorithm)
end

# Design: §9.2, §10.2, D-442, D-534.
"""
A model of `deployment` at `T` with a zero origin, its stepper bound from
`algorithm`, or none for `nothing`.
"""
function _materialize(deployment::Deployment, ::Type{T}, chunk_size::Int, algorithm) where {T}
    exec = compile(deployment.build, activation(deployment.build, T), deployment.schedule;
                   chunk_size)
    _set_origin!(exec.clock, 0//1, deployment.lattice.unit)   # a zero origin until `init!` (D-457)
    stepper = algorithm === nothing ? nothing : bind_stepper(algorithm, T, length(exec.xbuf))
    Model{T,typeof(exec),typeof(stepper)}(deployment, exec, stepper, false, false,
                                          DiagCell(EMPTY_DIAG), false, false)
end

# Design: §9.2, D-254.
Model(build::Build, ::Type{T} = Float64; chunk_size = 16, kw...) where {T} =
    Model(Deployment(build; kw...), T; chunk_size)
Model(root::AbstractComponent, ::Type{T} = Float64; kw...) where {T} =
    Model(build(root), T; kw...)

# --- the seeded-half scratch world (§14.8, D-213, D-481) ----------------------

# Design: §9.4.
"""The tag that keeps the services' activation apart from any other's."""
struct ServiceTag end

# Design: §14.10, D-272.
"""The number of directions one evaluation seeds."""
const SERVICE_WIDTH = 8

# Design: §9.4, §9.7, §14.8, §14.10, D-272.
"""
    ServiceDual

The scalar that [`trim!`](@ref) and [`linearize`](@ref) evaluate a model at, the
concrete `ForwardDiff.Dual{ServiceTag,Float64,8}`.

Its eight partials carry the derivatives along eight directions, the decisions
of a trim or the taps of a linearization. A call with more directions evaluates
once per eight. A build that lists it, as in
`build(root; activations = (Float64, ServiceDual))`, holds the
[activation](@ref g-activation) of both services, which neither then makes at
its first call.
"""
const ServiceDual = ForwardDiff.Dual{ServiceTag,Float64,SERVICE_WIDTH}

"""
Groups of the directions `1:n` that one evaluation seeds each, one empty group
where there is no direction or `seeded` is false.
"""
_seed_groups(n::Int, seeded::Bool = true) =
    n == 0 || !seeded ? (1:0,) : Iterators.partition(1:n, SERVICE_WIDTH)

"""The seed of `value` as direction `k` of a pass over `group`, constant outside it."""
_seed(value::Float64, k::Int, group) =
    ServiceDual(value, ForwardDiff.Partials(ntuple(j -> Float64(j + first(group) - 1 == k && k in group),
                                                   Val(SERVICE_WIDTH))))

# A frozen `Float64` read carries no partials, and its row is zero.
"""Write the group's partials of `reading` into row `i` of `J`, and return its value."""
function _readback!(J, i::Int, reading, group)
    for (slot, k) in enumerate(group)
        J[i, k] = reading isa ForwardDiff.Dual ? ForwardDiff.partials(reading, slot) : 0.0
    end
    ForwardDiff.value(reading)
end

# Design: §9.2, §14.8, D-317, D-534.
_scratch(model::Model, ::Type{T}) where {T} =
    _materialize(model.deployment, T, model.exec.chunk_size, nothing)

# Design: §13.4, §14.6, §14.8, §14.10, D-213, D-319.
"""
A nominal scratch at `condition` and `origin` with its establishing round run,
`op` the call its refusals name and `host` the host of its throws.
"""
function _established(model::Model, @nospecialize(condition), origin::Rational{Int}, op::Symbol,
                      host::Symbol)
    nominal = _scratch(model, Float64)
    _set_origin!(nominal.exec.clock, origin, model.deployment.lattice.unit)
    _establish_condition!(nominal.exec, condition, model.deployment.build, op)
    _hosted(_establishment_round!, nominal, 0, host)
    nominal
end

# Design: §9.4, §14.8, §14.10, D-213.
# A cell's write lifts its value leaf by leaf, so no constructor runs and nothing
# can refuse.
"""
A scratch at `ServiceDual` holding `nominal`'s state, root inputs, frozen cells
and clock, every partial zero.
"""
function _lifted(nominal::Model{Float64})
    build = nominal.deployment.build
    seeded = _scratch(nominal, ServiceDual)
    exec, source = seeded.exec, nominal.exec
    copyto!(exec.xbuf, source.xbuf)
    _copy_stores!(exec, source)
    for face in build.structure.root_inputs
        _copy_cell!(exec, source, ("", face))
    end
    _establish_frozen!(exec, source, build)
    _set_origin!(exec.clock, source.clock.t₀, nominal.deployment.lattice.unit)
    exec.clock.t = source.clock.t
    seeded
end

_copy_cell!(exec::Executor, source::Executor, key::Tuple{String,Symbol}) =
    scatter_cell!(exec.table, exec.act.layout.addr[key],
                  gather_cell(source.table, source.act.layout.addr[key]))

# A store's type is the same at every activation (build.jl's `declarations`,
# `_mstores`).
function _copy_stores!(exec::Executor, source::Executor)
    for (stores, source_stores) in ((exec.sstores, source.sstores), (exec.mstores, source.mstores)),
        ci in eachindex(stores)
        stores[ci] === nothing || (stores[ci][] = source_stores[ci][])
    end
end

# Design: §9.4, §14.3, D-213.
# A discrete producer's cells are pinned `Float64` at every activation, so this
# copies values. A continuous consumer embeds the zero partials as it reads.
function _establish_frozen!(seeded_exec::Executor{T}, nominal_exec::Executor, build::Build) where {T}
    for (ci, entry) in enumerate(build.structure.components)
        _frozen(entry.tier, T) || continue
        path = entry.path
        for name in _ports(build.outputs.components[ci])
            _copy_cell!(seeded_exec, nominal_exec, (path, name))
        end
    end
    nothing
end

# Design: §9.4, §13.4, D-213, D-481.
# A throw here is hosted on the scratch, so it names the scratch's cursor and
# writes nothing on the model, which `init!` has already made not consistent.
function _establish_frozen!(model::Model{T}, origin::Rational{Int}) where {T}
    build = model.deployment.build
    any(entry -> _frozen(entry.tier, T), build.structure.components) || return nothing
    exec = model.exec
    nominal = _scratch(model, Float64)
    nominal_exec = nominal.exec
    nominal_exec.xbuf .= _drop_partials.(exec.xbuf)
    _copy_stores!(nominal_exec, exec)
    for face in build.structure.root_inputs
        addr = nominal_exec.act.layout.addr[("", face)]
        value = gather_cell(exec.table, exec.act.layout.addr[("", face)])
        scatter_cell!(nominal_exec.table, addr, _drop_partials(_port_type(addr), value))
    end
    _set_origin!(nominal_exec.clock, origin, model.deployment.lattice.unit)
    _hosted(nominal, 0, :boundary_zero) do nominal
        # the phases boundary zero's own projection and round stand at (§13.4)
        _phase!(nominal.exec.cursor, :project)
        _projects!(nominal.exec.events, nominal.exec.xbuf, nominal.exec.cursor)
        _establishment_round!(nominal)
    end
    _establish_frozen!(exec, nominal_exec, build)
end

_drop_partials(::Type{P}, value) where {P} =
    reconstruct(P, Any[_drop_partials(leaf) for leaf in _leaf_values(value)], 0)
_drop_partials(leaf::ForwardDiff.Dual) = _drop_partials(ForwardDiff.value(leaf))
_drop_partials(leaf) = leaf

# Design: §10.2, §10.3, §10.4, §11.2, D-317, D-445, D-447, D-452.
# Nothing enforces that `settled!` writes nothing into the model, and the fresh
# table after a boundary inside a frame rests on it.
"""
    FrameHooks

The abstract type of the hooks a model's [frame](@ref g-frame) calls at its top
and at each settled [boundary](@ref g-boundary).

[`frame!`](@ref) takes one `FrameHooks` value, as do the model's
[`init!`](@ref), [`restore!`](@ref) and [`overlay!`](@ref), and calls two
functions on it.

- [`frame_top!`](@ref) runs first, before the frame touches any state. It is
  where external inputs arrive. It returns whether it wrote a value into the
  model, as a `Bool`.
- [`settled!`](@ref) runs at every settled boundary before integration resumes.
  Those boundaries are the end of each integration step, the frame top among
  them, each [localized](@ref g-localized) event time [`t*`](@ref g-t),
  [boundary zero](@ref g-boundary-zero) under `init!`, and the boundary
  `overlay!` or `restore!` settles. It reads the settled boundary and writes
  nothing into the model. It returns whether to abandon the frame's remainder,
  and `frame!` returns that value.

A subtype defines a method of each. Every boundary publishes before integration
resumes, so a subtype that publishes [snapshots](@ref g-snapshot) does it in
`settled!`. That method writes neither a [store](@ref g-store), a
[root input](@ref g-root-input) nor the [signal table](@ref g-signal-table),
since the next step's first stage reads the table the boundary left. A hook
that writes into the model does so in `frame_top!` and returns `true`. That
tells the integration method that its next step starts at a discontinuity,
which an adaptive method may act on. [`NoHooks`](@ref) does nothing and never abandons, for a model
stepped on its own. A [`Simulation`](@ref) passes hooks of its own, which apply
the staged input [batches](@ref g-batch) at the frame top and publish a snapshot
at each settled boundary.
"""
abstract type FrameHooks end

# Design: D-317.
"""
    NoHooks() -> NoHooks

The hooks of a model stepped on its own, which do nothing and never abandon a
[frame](@ref g-frame).

`NoHooks()` is the default `hooks` of [`frame!`](@ref) and of the model's
[`init!`](@ref), [`restore!`](@ref) and [`overlay!`](@ref). Its
[`frame_top!`](@ref) does nothing and its [`settled!`](@ref) returns `false`, so
a frame stepped with it always runs to its end and publishes nothing. See
[`FrameHooks`](@ref) for what hooks do.
"""
struct NoHooks <: FrameHooks end

# Design: §10.4, §13.4, D-317.
"""
    frame_top!(::NoHooks) -> Bool

Do nothing at the top of a model's [frame](@ref g-frame), before the frame
touches any state, and return `false`.

A model stepped on its own takes no staged inputs, so its frame starts from the
state as it stands and the hook writes nothing. See [`FrameHooks`](@ref) for the
contract every method keeps, and [`settled!`](@ref) for the other hook.
"""
frame_top!(::NoHooks) = false  # COV_EXCL_LINE

# Design: §10.3, §10.4, §13.4, D-317, D-447.
"""
    settled!(::NoHooks) -> Bool

Publish nothing at a settled [boundary](@ref g-boundary) of a model's
[frame](@ref g-frame), and return `false`.

A model stepped on its own publishes no [snapshot](@ref g-snapshot). It never
abandons the remainder of a frame, so [`frame!`](@ref) runs every frame to its
end. Like every `settled!` method, it writes nothing into the model, since the
next step's first stage reads the table the boundary left. See
[`FrameHooks`](@ref) for the contract every method keeps, and
[`frame_top!`](@ref) for the other hook.
"""
settled!(::NoHooks) = false  # COV_EXCL_LINE

# Design: D-318.
# The doors call it first, `frame!` and `trim!` too, never a stepping
# primitive. The `LoopHooks` method in sim.jl returns `nothing`, so dispatch
# compiles the check away on the loop's path.
"""Throw `ArgumentInvalid` if `model` is claimed and the hooks are not its simulation's."""
_claimed_gate(model::Model, ::FrameHooks, call::Symbol) =
    (@atomic :acquire model.claimed) && throw(DiagnosticError(ArgumentInvalid(
        call = call, reason = :claimed, argument = :model)))

# Design: §9.4, §13.4, §14.3, §14.5, §14.6, D-223, D-317, D-441, D-481, D-527.
"""
    init!(model::Model, condition = set(); t0 = 0,
          hooks::FrameHooks = NoHooks()) -> Nothing

Initialize the model from a [condition](@ref g-condition) on the declared
defaults, and run [boundary zero](@ref g-boundary-zero) at `t0`.

`init!` resets the state to the declared defaults, applies the condition's
overrides and sets the clock to `t0`. It sets every event [prior](@ref g-prior)
to not [holding](@ref g-edge-semantics). It then runs boundary zero, which
settles through `settled!(hooks)`, and the model becomes consistent.
A `Model` at a `Dual` has no events, and its discrete
[components](@ref g-component) never run there. Its boundary zero first
evaluates their outputs once at `Float64`, from the state `init!` set and
projected, and the model holds those values.

The condition is built with [`set`](@ref) and its combinators.
[Root inputs](@ref g-root-input) have no declared default, so the condition must
give every one of them a value.

The condition resolves, and its root inputs are checked, before any write. A
condition that does not resolve against the build is refused as
`ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`, and a root input it leaves without a value as
`UninitializedInputs`. A model claimed by a [`Simulation`](@ref) is refused as
`ArgumentInvalid`.

A second method takes the condition already resolved, and serves the
simulation's own `init!`.

A throw inside boundary zero arrives as a `StepError` at `t0`, with `boundary` 0
and host `:boundary_zero`, an `InterruptException` included. It leaves the
model not consistent. A throw from `settled!(hooks)` propagates as it is, the
model left not consistent.

# Keywords

- `t0`: the start time, held exact: a `Rational{Int}` or an integer, or a float
  at its exact value, so `-3//10` is the decimal and `-0.3` the float nearest
  it. Refused as `ArgumentInvalid` if not finite, if `Rational{Int}` cannot hold
  it exactly, as for `1e-4`, or if the run from it could take no frame.
- `hooks`: the [`FrameHooks`](@ref) boundary zero settles through,
  [`NoHooks`](@ref) for a model stepped on its own.
"""
function init!(model::Model{T}, condition = set(); kw...) where {T}
    _claimed_gate(model, get(kw, :hooks, NoHooks()), :init!)       # the claim is said first (D-318)
    plan = resolve_condition(condition, model.deployment.build, T)   # both refusals precede every write
    assert_total(plan, model.deployment.build.structure, :init!)     # (§14.6): all-or-nothing
    init!(model, plan; kw...)
end

function init!(model::Model{T}, plan::ConditionPlan; t0 = 0,
               hooks::FrameHooks = NoHooks()) where {T}
    _claimed_gate(model, hooks, :init!)
    origin = _check_origin(model, :init!, t0)
    exec = model.exec
    @atomic :release model.consistent = false   # the door's first write (D-527)
    establish_defaults!(exec.xbuf, exec.sstores, exec.mstores,
                        model.deployment.build.structure.components,
                        activation(model.deployment.build, T).decls)   # D-063's reset
    _apply_plan!(model, plan)
    # the origin exact, and the clock the float nearest it in the model's scalar (D-260, D-457, D-458)
    _set_origin!(exec.clock, origin, model.deployment.lattice.unit)
    fill!(exec.events.prior, false)   # every prior not-holding (§10.6)
    # the stepper's carried state as bound, so the run is a function of the condition (D-452)
    reset_stepper!(model.stepper)
    _establish_frozen!(model, origin)   # a non-nominal scalar's frozen cells, hosted on its scratch (D-481)
    _hosted(boundary_zero!, model, 0, :boundary_zero)
    settled!(hooks)                   # the boundary-zero snapshot (§11.2, §14.5)
    @atomic :release model.consistent = true   # boundary zero completed (D-317)
    nothing
end

# Design: D-450, D-457.
"""
Return `t0` as an exact origin, or throw `ArgumentInvalid` where `_origin`
refuses it or the run from it could take no frame.
"""
function _check_origin(model::Model, call::Symbol, t0)
    origin = _origin(call, t0, model.deployment)
    _last_frame(model.deployment, _origin_clock(origin)) ≥ 1 ||
        throw(DiagnosticError(ArgumentInvalid(call = call, reason = :range, argument = :t0,
                                              value = t0)))
    origin
end

# Design: D-457.
"""`t0` at its exact value as a `Rational{Int}`, or `nothing` where it has none."""
_exact_origin(t0::Union{Integer,Rational{<:Integer}}) = Rational{Int}(t0)
# `Rational{Int}` rationalizes a float whose exact value needs a denominator
# past `Int`, such as `1e-4`, so the result is compared with the float exactly.
function _exact_origin(t0::AbstractFloat)
    isfinite(t0) || return nothing
    origin = Rational{Int}(t0)
    origin == t0 ? origin : nothing
end
_exact_origin(t0) = nothing
"""
Return `t0` at its exact value, or throw `ArgumentInvalid` where it has none or
the clock's integers cannot carry its run.
"""
function _origin(call::Symbol, t0, deployment::Deployment)
    origin = _exact_or_nothing() do
        exact = _exact_origin(t0)
        exact === nothing || _clock_integers(exact, deployment)
        exact
    end
    origin === nothing && throw(DiagnosticError(ArgumentInvalid(
        call = call, reason = :range, argument = :t0, value = t0)))
    origin
end

# Design: D-457.
# The loop's clock arithmetic is unchecked. This checks it at the run's two
# ends, the origin and one frame past the last, since every count, product and
# sum the loop forms stays within theirs.
"""
Return the origin's grid integers on the deployment's lattice, or throw
`OverflowError` where they cannot carry the run.
"""
function _clock_integers(t₀::Rational{Int}, deployment::Deployment)
    lattice = deployment.lattice
    integers = _grid_integers(t₀, lattice.unit)
    steps = cld(lattice.frame * denominator(lattice.bound), numerator(lattice.bound))
    last = _last_frame(deployment, _origin_clock(t₀))
    mul, add = Base.Checked.checked_mul, Base.Checked.checked_add
    _instant(integers..., 0, 0, lattice.frame, steps, mul, add)
    _instant(integers..., last * lattice.frame, steps, lattice.frame, steps, mul, add)
    integers
end

# Design: §12.6, §14.1, §14.3, D-273, D-429, D-445, D-527.
"""
    overlay!(model::Model, condition = set();
             hooks::FrameHooks = NoHooks()) -> Nothing

Write a [condition](@ref g-condition) onto the model's state at rest, and settle
the result through the hooks.

The condition overwrites the [stores](@ref g-store) it names. Every other store,
the clock and the event [priors](@ref g-prior) are kept. A partial store entry
merges onto the current store rather than the declared default.
[Root-input](@ref g-root-input) entries write the root inputs'
[cells](@ref g-cell). None is required, since every root input already holds a
value.

The overlaid state then settles. An overlaid `x` is
[projected](@ref g-projection), and [events](@ref g-state-event) fire until none
is left to fire or the [firing budget](@ref g-firing-budget) stops them. A
`Model` at a `Dual` has no events. No discrete output stage and no `s_update`
runs. An overlaid discrete store is therefore the state of the
[component](@ref g-component)'s next [tick](@ref g-tick), and its held output
stays until that tick. An event the overlay moves into
[holding](@ref g-edge-semantics) fires at once. The settled
[boundary](@ref g-boundary) goes through `settled!(hooks)`, and the model is
consistent again.

`overlay!` needs what [`checkpoint`](@ref) needs, the model consistent and
its clock on a [frame top](@ref g-frame). Otherwise it is refused as
`ServiceLifecycle` or `CheckpointMidFrame`. The condition resolves against the
build with [`init!`](@ref)'s diagnostics, so one that does not resolve is
refused as `ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`. A model claimed by a [`Simulation`](@ref) is refused as
`ArgumentInvalid`.

A second method takes the condition already resolved, and serves the
simulation's own `overlay!`.

A throw inside the settling, an `InterruptException` included, arrives as a
`StepError` with host `:overlay` and the frame the clock sits at. It leaves the
model not consistent, with the stores partly written as a failed
[boundary zero](@ref g-boundary-zero) leaves them. A throw from
`settled!(hooks)` propagates as it is, the model left not consistent.

# Keywords

- `hooks`: the [`FrameHooks`](@ref) the settled boundary goes through,
  [`NoHooks`](@ref) for a model stepped on its own.
"""
function overlay!(model::Model{T}, condition = set(); kw...) where {T}
    _claimed_gate(model, get(kw, :hooks, NoHooks()), :overlay!)
    _assert_at_rest(model, :overlay!)   # the stores are the merge base, so the gate precedes the resolve
    plan = resolve_condition(condition, model.deployment.build, T;
                             base = _held_stores(model.exec))
    overlay!(model, plan; kw...)
end

# A plan carries the merge base it was resolved with, so one resolved with the
# default `base` merges a partial store entry onto the declared default.
function overlay!(model::Model, plan::ConditionPlan; hooks::FrameHooks = NoHooks())
    _claimed_gate(model, hooks, :overlay!)
    k = _assert_at_rest(model, :overlay!)
    @atomic :release model.consistent = false   # the door's first write (D-527)
    _apply_plan!(model, plan)
    discontinuity!(model.stepper)       # the overlaid state is a discontinuity (D-452)
    _hosted(offtick_boundary!, model, k, :overlay)   # the settling: the empty due set
    settled!(hooks)                   # the overlay boundary's snapshot (§11.2, §12.6)
    @atomic :release model.consistent = true
    nothing
end

# Design: §14.1, D-429.
"""The value component `ci`'s store `:s` or `:m` holds at rest, as a merge base."""
_held_stores(exec::Executor) = (store, ci) -> _stores(exec, store)[ci][]

# Design: D-318.
apply!(model::Model, plan::ConditionPlan) =
    (_claimed_gate(model, NoHooks(), :apply!); _apply_plan!(model, plan))
_apply_plan!(model::Model, plan::ConditionPlan) = apply!(model.exec, plan)

# Design: §9.8.
"""
    phase_bodies(model::Model) -> NamedTuple
    phase_bodies(sim::Simulation) -> NamedTuple

Return the compiled [phase bodies](@ref g-measurement-seam) the loop runs, bound
over the model's own [buffers](@ref g-buffer).

The bodies are the ones the loop runs, not copies, so an allocation measurement
over them measures the loop itself. A simulation's are its model's.

The named tuple holds four bodies, `sweep_1`, `sweep_2`, `rhs` and `ticks`, and
two dictionaries of zero-argument callables over the same buffers. `events`
holds the [guard](@ref g-guard) and the handler of each event, keyed by
`(path, name)`. `projections` holds the `x_projection` call of each
[component](@ref g-component) that declares one, keyed by path.

The set is fixed. A model with no discrete components still gets `ticks`, which
does nothing, so code over the bodies needs no branch per model.
"""
phase_bodies(model::Model) = model.exec.bodies

# --- the grid (§10.4, §10.5, D-445) ---------------------------------------------

# Design: §10.4, D-260, D-456.
"""The `Float64` nearest frame top `k`, `t₀ + k·Δt_frame`, not yet in the clock's scalar."""
_grid_time(model::Model, k::Int) = _instant(model.exec.clock, k * model.deployment.lattice.frame)

# Design: §10.4, D-445, D-449, D-456.
"""The float nearest the due instant `t₀ + n·Δt_base`, `n` its base-tick index."""
_tick_time(model::Model, n::Int) = _instant(model.exec.clock, n * model.deployment.lattice.base)

# Design: §10.5, D-445.
# `Lattice`'s `max_frame` keeps both results inside `Int`.
"""
Return the first base-tick index past `position`, in units from `t₀`, that some
row's gate admits, and its position, or `(0, typemax(Int))` with no row.
"""
function _next_due(rows::Vector{ScheduleEntry}, base::Int, position::Int)
    isempty(rows) && return (0, typemax(Int))
    first_tick = fld(position, base) + 1
    tick = typemax(Int)
    for row in rows
        tick = min(tick, first_tick + mod(row.Φ - first_tick, row.D))
    end
    (tick, tick * base)
end

# Design: §10.5, §12.4, §12.6, D-260, D-450, D-456, D-457, D-458.
# The slack is a few ulps at the larger of `|t|` and `|t₀|`, where `t - t₀` and
# `t₀ + k·Δt_frame` round. `0.3/0.1` is `2.9999999999999996`, and frame 3 from
# the float origin `-0.3` reads about `1.1e-17`, far past its own ulps.
_frame_slack(t::Real, t₀::Real, Δt_frame::Float64) = 4 * eps(max(abs(t), abs(t₀))) / Δt_frame
# The doors' check for `_frames_to`, its count before the conversion, so the
# two formulas change together.
"""Whether the bound `t` lands on a frame at most `last_frame`, an infinite `t` always."""
_frames_fit(t::Real, t₀::Real, Δt_frame::Float64, last_frame::Int) =
    isinf(t) || (t - t₀) / Δt_frame - _frame_slack(t, t₀, Δt_frame) ≤ last_frame
# A bound at or before the origin is frame 0, whatever its distance, so the
# rounding never meets a count past `Int` on that side.
"""Whole frames from the origin `t₀` until the frame top first reaches the bound `t`."""
function _frames_to(t::Real, t₀::Real, Δt_frame::Float64)
    isinf(t) && return typemax(Int)
    count = (t - t₀) / Δt_frame - _frame_slack(t, t₀, Δt_frame)
    count ≤ 0 ? 0 : ceil(Int, count)
end
"""The last frame top at or before `t`."""
_frame_at(t::Real, t₀::Real, Δt_frame::Float64) =
    floor(Int, (t - t₀) / Δt_frame + _frame_slack(t, t₀, Δt_frame))

# Design: §10.5, D-445, D-450, D-458.
# Two instants `δ` apart keep distinct clocks while `|t| < 2^52·δ`, and frame
# `k`'s end `t` has `|t| ≤ |t₀| + 2·k·Δt_frame`. `reach` is `2^50·δ`, leaving a
# factor 4 as the margin for the float arithmetic here.
"""
The last frame a run from the origin `t₀` may take, the lesser of `max_frame`
and the last frame whose clocks the origin resolves.
"""
function _last_frame(deployment::Deployment, t₀::Float64)
    lattice = deployment.lattice
    room = (lattice.reach - abs(t₀)) / (2 * Float64(deployment.Δt_frame))   # k < room
    min(lattice.max_frame, room ≤ 1 ? 0 : ceil(Int, room) - 1)
end
_last_frame(model::Model) = _last_frame(model.deployment, _origin_clock(model.exec.clock.t₀))

# Design: §12.6, D-445.
_frames_fit(deployment::Deployment, t::Real, t₀::Real) =
    _frames_fit(t, _origin_clock(t₀), Float64(deployment.Δt_frame),
                _last_frame(deployment, _origin_clock(t₀)))
_frames_to(deployment::Deployment, t::Real, t₀::Real) =
    _frames_to(t, _origin_clock(t₀), Float64(deployment.Δt_frame))
_frame_at(deployment::Deployment, t::Real, t₀::Real) =
    _frame_at(t, _origin_clock(t₀), Float64(deployment.Δt_frame))
_frames_fit(model::Model, t::Real) = _frames_fit(model.deployment, t, model.exec.clock.t₀)
_frames_to(model::Model, t::Real) = _frames_to(model.deployment, t, model.exec.clock.t₀)

# --- evaluation ---------------------------------------------------------------

# Design: §5.3.
"""Run one RHS evaluation, leaving `ẋbuf` the derivative of whatever `xbuf` holds."""
@inline function evaluate!(exec::Executor)
    exec.cursor.index += 1          # §13.4: the stage ordinal counts RHS evaluations,
    exec.bodies.sweep_1()           # so the backends stay untouched
    exec.bodies.sweep_2()
    exec.bodies.rhs()
    nothing
end

# Design: §10.3, D-447.
@inline function evaluate!(model::Model)
    model.fresh || return evaluate!(model.exec)
    model.fresh = false
    model.exec.cursor.index += 1
    model.exec.bodies.rhs()
    nothing
end

# Design: §5.3, §6.3, §10.2, §10.5, §10.6, §11.8, §14.5, D-185, D-205, D-317,
# D-429, D-445, D-452.
"""
Run the boundary routine over `due`, a base-tick index, `nothing` where nothing
is due, or `ESTABLISH` at boundary zero.
"""
@inline function run_boundary!(model::Model, due)
    _phase!(model.exec.cursor, :project)
    _projects!(model.exec.events, model.exec.xbuf, model.exec.cursor)
    fired = event_phase!(model, due)
    run_ticks!(model, due)
    (fired || due !== nothing) && discontinuity!(model.stepper)
    nothing
end

@inline run_ticks!(::Model, ::Nothing) = nothing
@inline run_ticks!(model::Model, tick::Int) =
    (_phase!(model.exec.cursor, :ticks); model.exec.bodies.ticks(tick); nothing)
@inline run_ticks!(model::Model, ::Establish) =
    (_phase!(model.exec.cursor, :ticks); model.exec.bodies.ticks(0); nothing)

# Design: §5.3, §10.6.
@inline boundary!(model::Model, tick::Int) = run_boundary!(model, tick)

# Design: §10.5, D-185.
@inline offtick_boundary!(model::Model) = run_boundary!(model, nothing)

# Design: §6.3, §9.4, §13.4, §14.5, §14.6, D-205, D-223, D-274, D-317, D-481.
# Never called bare. `init!` hosts it, after its nominal half has established
# the frozen cells, which no entry here writes.
@inline boundary_zero!(model::Model) = run_boundary!(model, ESTABLISH)

# Design: §10.6, §14.5, D-205.
@inline _round!(exec::Executor, tick::Int) =
    (exec.bodies.sweep_1(tick); exec.bodies.sweep_2(tick); nothing)
@inline _round!(exec::Executor, ::Nothing) =
    (exec.bodies.sweep_1(); exec.bodies.sweep_2(); nothing)
@inline _round!(exec::Executor, tick::Establish) =
    (exec.bodies.sweep_1(tick); exec.bodies.sweep_2(tick); nothing)
@inline _round!(model::Model, tick) = _round!(model.exec, tick)

# Design: §14.5, §14.8, D-205, D-213, D-481.
@inline _establishment_round!(model::Model) =
    (_phase!(model.exec.cursor, :round, 1); _round!(model, ESTABLISH); nothing)

# Design: §10.6, D-191, D-452.
# The first round runs even with no events, since it is the boundary sweep.
"""Run the event phase to quiescence and return whether any handler fired."""
function event_phase!(model::Model, tick)
    events, cursor = model.exec.events, model.exec.cursor
    _phase!(cursor, :round, 1)       # §13.4: the boundary sweep is round 1, and the guard
    _round!(model, tick)            # walk and the fire walk of a round carry its index
    n_events = length(events.prior)
    n_events == 0 && return false
    fired = false
    copyto!(events.last, events.prior)
    fill!(events.count, 0)
    fill!(events.warned, false)
    budget = model.deployment.firing_budget
    while true
        _guards!(events, model.exec.table, model.exec.xbuf, model.exec.cursor)
        fill!(events.comp_fired, false)
        any_fired = false
        for i in 1:n_events
            edge = !events.last[i] && events.now[i]
            eligible = edge && events.count[i] < budget
            if edge && !eligible && !events.warned[i]
                events.warned[i] = true       # at most one report per event per boundary
                (path, name) = events.names[i]
                # the frame's own cell (§11.8, D-317): folded at the next frame top
                report_cell!(model.frame_diag,
                             FiringBudget(path, name, _seconds(model.exec.clock.t), budget,
                                          events.count[i]))
            end
            firing = eligible && !events.comp_fired[events.owner[i]]
            events.fire[i] = firing
            if firing
                events.comp_fired[events.owner[i]] = true
                events.count[i] += 1
                any_fired = true
            end
            # A blocked edge stays unconsumed (D-191).
            (eligible && !firing) || (events.last[i] = events.now[i])
        end
        any_fired || break
        fired = true
        _fire!(events, model.exec.table, model.exec.xbuf, model.exec.cursor)
        cursor.index += 1
        _round!(model, tick)
    end
    copyto!(events.prior, events.last)
    fired
end

# --- the stepper seam, framework side (§10.2, D-452) ----------------------------

@inline integrate!(model::Model, h) =
    (integrate_step!(model, h, model.exec.clock.t + h, nothing, false); nothing)

# Design: §10.2, §10.3, §13.4, D-157, D-447, D-452, D-460.
# A rejected attempt leaves its stages in the table, so the next one sweeps.
# The attempt after the budget's last takes the floor's length, which
# `_at_floor` accepts, so a step makes at most `attempt_budget + 1` attempts.
"""
Step from the clock, offered `h` first and never past `t_limit`, and return the
accepted length, `k` the frame a nonfinite report names, `fresh` a fresh table.
"""
@inline function integrate_step!(model::Model, h, t_limit, k::Union{Nothing,Int}, fresh::Bool)
    exec = model.exec
    cursor, clock = exec.cursor, exec.clock
    t = clock.t
    if isempty(exec.xbuf)
        _phase!(cursor, :integrate)
        clock.t = t + h
        return h
    end
    attempt = 0
    while true
        attempt += 1
        _phase!(cursor, :integrate)     # §13.4: `evaluate!` counts the stages from here
        cursor.attempt = attempt
        model.fresh = fresh
        accepted = attempt!(model.stepper, model, h)
        model.fresh = false
        # no shorter step is allowed, so the floor's attempt is taken (D-460)
        accepted || (_at_floor(model, h, t, t_limit) &&
                     (accepted = _report_floor!(model, t, h, attempt, :rejected)))
        if accepted
            clock.t = t + h
            xnext = end_point(model.stepper)
            _check_finite!(model, xnext, k)
            copyto!(exec.xbuf, xnext)
            return h
        end
        copyto!(exec.xbuf, first(start_point(model.stepper)))
        clock.t = t
        fresh = false
        if attempt == model.deployment.attempt_budget
            h = _shaped(model, Float64(model.deployment.h_min), t, t_limit)
            _report_floor!(model, t, h, attempt, :budget)
        else
            h = _shaped(model, propose(model.stepper), t, t_limit)
        end
    end
end

# Design: §10.2, §10.5, D-460.
# A `NaN` proposal is refused here, since the clamp would read it as the whole
# remainder. The doors refuse a run whose clock cannot resolve `h_min`, so
# every shaped length advances the clock.
"""The length of a step from `t` toward `t_limit` shaped from the backend's `proposal`."""
@inline function _shaped(model::Model, proposal::Float64, t, t_limit)
    remaining = t_limit - t
    steps = _shaped_steps(model, proposal, t, t_limit)
    h = steps == 1 ? remaining : remaining / steps
    isnan(proposal) && _refuse_nan_proposal(model, proposal, t)   # the throw is the cold path
    h
end

# The slack, as `_frame_slack`'s, makes a constant proposal that divides the
# distance take its count and no step more. The counts stay floats, so no
# distance overflows them.
"""The step count `_shaped` divides by, as a float, with a `NaN` proposal passed through."""
@inline function _shaped_steps(model::Model, proposal::Float64, t, t_limit)
    deployment = model.deployment
    r = _seconds(t_limit - t)
    h_min = Float64(deployment.h_min)
    cap = max(min(proposal, Float64(deployment.h_max)), h_min)
    slack = 4 * eps(max(abs(_seconds(t)), abs(_seconds(t_limit))))
    floor_steps = max(1.0, floor((r + slack) / h_min))
    cap ≥ r ? 1.0 : max(1.0, min(ceil((r - slack) / cap), floor_steps))
end
_floor_steps(model::Model, t, t_limit) =
    _shaped_steps(model, Float64(model.deployment.h_min), t, t_limit)

# Design: D-460.
@inline _at_floor(model::Model, h, t, t_limit) =
    _seconds(h) ≤ _seconds((t_limit - t) / _floor_steps(model, t, t_limit))

# Design: §11.8, D-460.
"""File the floor's warning once a frame at most, and return `true` as the acceptance."""
@noinline function _report_floor!(model::Model, t, h, attempts::Int, reason::Symbol)
    model.floor_reported && return true
    model.floor_reported = true
    report_cell!(model.frame_diag, StepFloor(_seconds(t), _seconds(h),
                                             Float64(model.deployment.h_min), attempts, reason))
    true
end

# Design: §13.4, D-502.
@noinline function _refuse_nan_proposal(model::Model, proposal, t)
    _phase!(model.exec.cursor, :integrate)
    throw(InternalInvariant(
        "the backend proposed a step of $proposal s at t = $(_seconds(t)) s, which is not " *
        "a number (§10.2)"))
end

# Design: D-452.
"""
The clock at the end of a step from `t` offered `h` toward `t_next`, of which
the backend accepted `h_accepted`.
"""
@inline _step_end(t, h, h_accepted, t_next, t_limit) =
    h_accepted == h ? oftype(t, t_next) :
    h_accepted == t_limit - t ? oftype(t, t_limit) : t + h_accepted

# Design: §13.4, D-157.
@inline function _check_finite!(model::Model, x::Vector, k::Union{Nothing,Int})
    @inbounds for i in eachindex(x)
        isfinite(x[i]) || _nonfinite(model, x, i, k)   # the throw is the cold path
    end
    nothing
end

# Design: D-317.
# Thrown as a fail-fast `DiagnosticError`, which `_species` unwraps into the
# `StepError`'s `cause`.
@noinline function _nonfinite(model::Model, x::Vector, flat_index::Int, k::Union{Nothing,Int})
    exec = model.exec
    xblocks = exec.act.layout.xblocks
    owner = findfirst(b -> flat_index in b, xblocks)::Int
    cursor = exec.cursor                      # the phase and the attempt stay the integrate's, but
    cursor.comp = owner; cursor.fn = FN_NONE  # the sweep is the framework's own act between the
    cursor.index = 0                          # stages and the commit — no stage, so no ordinal
    x_leaf_names = leaf_names(typeof(_keyed(exec.act.decls[owner].x, default_name(x_init))))
    throw(DiagnosticError(NonfiniteState(
        path = model.deployment.build.structure.components[owner].path,
        leaf = x_leaf_names[flat_index - first(xblocks[owner]) + 1],
        value = x[flat_index],
        t = _seconds(exec.clock.t),
        # the frame-entry index: the frame loop names its frame, since a step may
        # end inside it (D-445), and a bare `integrate!` rounds the clock onto the
        # frame top it ends at
        boundary = (k === nothing ?
                    round(Int, (_seconds(exec.clock.t) - _origin_clock(exec.clock.t₀)) /
                               Float64(model.deployment.Δt_frame)) : k) - 1)))
end

# Design: §9.2, §11.8, D-250.
"""
    warnings(model::Model) -> Vector{Diagnostic}
    warnings(sim::Simulation) -> Vector{Diagnostic}

Return the warnings that constructing the model's build and deployment
raised.

The list is the build's warnings followed by the deployment's. A simulation's
list is its model's. A warning raised while a run changes state goes to the
[status](@ref g-framework-status) each [snapshot](@ref g-snapshot) carries, so
nothing raised at run time is listed here.
"""
warnings(model::Model) = vcat(warnings(model.deployment.build), warnings(model.deployment))

# --- reading and writing the table outside the loop (§8.6) --------------------
# These are dictionary-driven and off the measured path, so no phase body calls
# them.

# Design: §7.3, §11.2, §11.3, §14.4, Appendix B, D-317, D-437, D-440, D-488,
# D-511, D-516.
"""
    signal(model::Model, path::String, name::Union{Nothing,Symbol,AbstractString} = nothing) -> Any
    signal(sim::Simulation, path::String, name::Union{Nothing,Symbol,AbstractString} = nothing) -> Any

Return a [signal](@ref g-signal)'s current value in the model's
[signal table](@ref g-signal-table).

`path` names a [component](@ref g-component), and `name` is a name the table
holds there, a `Symbol` or a string, matched whole. At a
[primitive](@ref g-primitive)'s path the names are its output
[ports](@ref g-port). An [assembly](@ref g-assembly)'s own path addresses its
output faces, which resolve to the [cells](@ref g-cell) they derive from. The
empty path addresses the [root inputs](@ref g-root-input) and the outputs the
root exports, or a primitive root's own ports. A string is the name itself,
never an address. So `signal(sim, "", "pose")` reads the face `pose`, and
`signal(sim, "", "pose.q[2]")` is refused as a name the table does not hold. Leave the name out to read a [bare](@ref g-bare-contract) port,
the port `y`, as in
`signal(sim, "integrator")`. Below the root, the name of an input
[face](@ref g-face) reads the cell that feeds it, a root input or the feeding
component's port.

`signal`, [`state`](@ref) and [`modes`](@ref) are the
[value reads](@ref g-value-read). Each returns what one home holds, and Julia's
own access walks the value, as in `signal(sim, "plant", :pose).q[2]`. A
[selector](@ref g-selector) takes a [leaf address](@ref g-leaf-address) instead,
and [`gather`](@ref) evaluates one now.

The value follows whether the model is consistent. Before the first [`init!`](@ref) the
[stores](@ref g-store) hold their declared initial values and the table what the
build's [probe](@ref g-probe) evaluation left. While the model is consistent it
holds a settled [boundary](@ref g-boundary). After a throw it holds what the throw left,
so the read explains a failed `init!` or a failed [frame](@ref g-frame).

A path naming no component is refused as `PathResolution`, with the children of
the level it stopped at. Any other miss is refused as `ReadResolution`, a name
the path does not hold or a name left out where the output
[contract](@ref g-contract) is named or at an assembly. The names in hand
include the path's inputs.

A simulation's `signal(sim, path, name)` reads its model's, and is refused as
`ServiceLifecycle` while the simulation runs. A published
[snapshot](@ref g-snapshot) serves a running simulation, as in
`signal(latest(sim), path, name)`.

# Examples

```jldoctest
julia> import Redstone: Group, Simulation, init!, set, signal, step!

julia> import Redstone.Library: Integrator

julia> tank = Group((; integrator = Integrator(; x0 = 0.0));
                    input_wires = "rate" => "integrator/u",
                    output_wires = "integrator/y" => "level");

julia> sim = Simulation(tank; Δt_frame = 1//4);

julia> init!(sim, set(u = (rate = 2.0,)));

julia> step!(sim; frames = 2);

julia> signal(sim, "integrator")
1.0

julia> signal(sim, "", :level)
1.0
```
"""
signal(model::Model, path::String, name::Union{Nothing,Symbol,AbstractString} = nothing) =
    gather_cell(model.exec.table, signal_addr(model.deployment.build, model.exec.act.layout, path, name))

# Design: §7.3, §11.3, §14.4, Appendix B, D-317, D-440, D-488.
"""
    state(model::Model, path::String) -> Any
    state(sim::Simulation, path::String) -> Any

Return the state of the [component](@ref g-component) at `path`, from whichever
[store](@ref g-store) holds it.

A [continuous component](@ref g-continuous-component)'s state is its `x`, read
from the model's flat state [buffer](@ref g-buffer). A discrete component's is
its `s`, read from its own store. `state` is a [value read](@ref g-value-read),
so the state is read whole, and Julia's own access walks it, as in
`state(sim, "plant").q[2]`. A component with no state reads `nothing`. For a
component's modes, see [`modes`](@ref). A [selector](@ref g-selector) such as
[`get_state`](@ref) takes a [leaf address](@ref g-leaf-address), and
[`gather`](@ref) evaluates one now.

The value follows whether the model is consistent. Before the first [`init!`](@ref) the
stores hold their declared initial values and the
[table](@ref g-signal-table) what the build's [probe](@ref g-probe) evaluation
left. While the model is consistent it holds a settled [boundary](@ref g-boundary). After a
throw it holds what the throw left, so the read explains a failed `init!` or a
failed [frame](@ref g-frame).

A path naming no component is refused as `PathResolution`, with the children of
the level it stopped at.

A simulation's state is its model's, and the read is refused as
`ServiceLifecycle` while the simulation runs.
"""
function state(model::Model{T}, path::String) where {T}
    ci = _component_index(model, :state, path)
    ci === nothing && return nothing
    model.exec.sstores[ci] === nothing || return model.exec.sstores[ci][]
    decl = declarations(model.deployment.build.structure.components[ci].instance, CONTINUOUS, T)
    x_offset = first(model.exec.act.layout.xblocks[ci]) - 1
    reconstruct(typeof(decl.x), model.exec.xbuf, x_offset)
end

# Design: §7.3, §11.3, §14.4, Appendix B, D-317, D-440, D-488, D-490.
"""
    modes(model::Model, path::String) -> Any
    modes(sim::Simulation, path::String) -> Any

Return the modes of the [component](@ref g-component) at `path`, from its `m`
[store](@ref g-store).

The read changes nothing. Within a [frame](@ref g-frame) only the component's
event handlers write its modes, and `init!`, `overlay!` and `restore!` write
them at rest. A component with no modes reads `nothing`. For the rest of a
component's state, see [`state`](@ref).

`modes` is a [value read](@ref g-value-read), so the modes are read whole, and
Julia's own access walks them, as in `modes(sim, "engine").phase`. The
[selector](@ref g-selector) [`get_mode`](@ref) takes a
[leaf address](@ref g-leaf-address) instead, and [`gather`](@ref) evaluates one
now.

The value follows whether the model is consistent. Before the first [`init!`](@ref) the
stores hold their declared initial values. While the model is consistent they
hold a settled [boundary](@ref g-boundary). After a throw they hold what the throw left, so the
read explains a failed `init!` or a failed frame.

A path naming no component is refused as `PathResolution`, with the children of
the level it stopped at.

A simulation's modes are its model's, and the read is refused as
`ServiceLifecycle` while the simulation runs.
"""
function modes(model::Model, path::String)
    ci = _component_index(model, :modes, path)
    ci === nothing && return nothing
    store = model.exec.mstores[ci]
    store === nothing ? nothing : store[]
end

# Design: §11.2, §11.3, §14.4, §14.9, §14.10, D-406, D-407, D-488.
# The `Taps` method is linearize.jl's, where `Taps` is defined.
"""
    gather(model::Model, selector) -> Any
    gather(model::Model, read_set::Reads) -> NamedTuple
    gather(model::Model, tap_set::Taps) -> NamedTuple
    gather(sim::Simulation, selector) -> Any
    gather(sim::Simulation, read_set::Reads) -> NamedTuple
    gather(sim::Simulation, tap_set::Taps) -> NamedTuple

Evaluate a [selector](@ref g-selector), a [read set](@ref g-read-set) or a
[tap set](@ref g-taps) on the model now.

A selector returns its value. A read set returns a `NamedTuple` of values
labeled as [`reads`](@ref) labels them, and a read set mounted with
[`at`](@ref) resolves below its prefix. A tap set returns
`(x = …, u = …, y = …)`, each of its lists' labeled values. An address means
here what it means in a trim problem or a [binding](@ref g-binding), so
`gather` shows what such a read set reads at the model's current state.

A selector takes a [leaf address](@ref g-leaf-address), and `gather` evaluates
it now. [`signal`](@ref), [`state`](@ref) and [`modes`](@ref), the
[value reads](@ref g-value-read), each return what one home holds, and Julia's
own access walks the value. `gather` serves several
values in one call, a read set or a tap set already in hand such as a trim
problem's, a read only a selector names such as an inner assembly's input
face, and reads under a shared prefix, which a mount states once.

The value follows whether the model is consistent. Before the first [`init!`](@ref) the
[stores](@ref g-store) hold their declared initial values and the
[table](@ref g-signal-table) what the build's [probe](@ref g-probe) evaluation
left. While the model is consistent it holds a settled [boundary](@ref g-boundary). After a
throw it holds what the throw left, so the read explains a failed `init!` or a
failed [frame](@ref g-frame).

A path naming no [component](@ref g-component) is refused as `PathResolution`,
and any other selector that does not resolve as `ReadResolution`. A lone
selector's refusal is thrown alone, and a read set's are collected into one
throw. A tap set's lists are evaluated in the order `x`, `u`, `y`, and the
first list with a refusal throws its own. [`get_deriv`](@ref) is refused,
since a model between frames holds no derivative of its state;
[`trim!`](@ref) and [`linearize`](@ref) read it. A bare `NamedTuple` of
selectors in place of a read set is refused as `ReadSetMisuse`.

A simulation's `gather` reads its model's, and is refused as
`ServiceLifecycle` while the simulation runs. A published
[snapshot](@ref g-snapshot) takes the same calls and serves a running
simulation, as in `gather(latest(sim), selector)`. A [device](@ref g-device)'s
`gather(handle, snapshot)` runs its binding's reads.
"""
gather(model::Model{T}, selector::ReadSelector) where {T} =
    gather_selector(selector, model.deployment.build, T, :model, model.exec)
gather(model::Model{T}, @nospecialize(read_set::Reads)) where {T} =
    gather_read_set(read_set, model.deployment.build, T, :model, model.exec)
gather(::Model, @nospecialize(other)) = _not_a_read_set(other)

# Design: D-440.
"""
The index of the primitive at `path`, or `nothing` at an assembly, a path naming
no component thrown as `PathResolution`.
"""
function _component_index(model::Model, call::Symbol, path::String)
    refuse_path(call, model.exec.act.layout.component_paths, path)
    findfirst(entry -> entry.path == path, model.deployment.build.structure.components)
end

# Design: §13.4, D-441, D-527.
# `f` takes the model, so a caller whose model's type is not inferred passes a
# named function and builds no closure. A service's stretch holds model code
# alone. Stretches never nest, since `_wrap_step` refuses a `StepError`.
"""
Run the stretch `f(model)`, and rethrow a throw out of it as a `StepError` after
marking `model` not consistent.
"""
@inline function _hosted(f, model::Model, entry_boundary::Int, host::Symbol)
    _clear_dispatch!(model.exec.cursor)   # a failed stretch left its failing stage there
    try
        f(model)
    catch err
        model.fresh = false
        @atomic :release model.consistent = false   # whatever the host (D-527)
        rethrow(_wrap_step(model, entry_boundary, host, err))
    end
end

# Design: §13.4, D-059.
# The only `StepError` constructor, and `_hosted` its only caller.
"""The `StepError` that `err` becomes, framed from `model`'s cursor and clock."""
function _wrap_step(model::Model, entry_boundary::Int, host::Symbol, err)
    err isa StepError && throw(InternalInvariant(
        "a StepError reached the catch site (§13.4), which is its only constructor — " *
        "something inside the boundary sequence wrapped one"))
    cursor = model.exec.cursor
    StepError(CursorFrame(cursor.comp == 0 ? nothing :
                              model.deployment.build.structure.components[cursor.comp].path,
                          _fn_name(cursor.fn), cursor.phase, cursor.index, cursor.attempt),
              _seconds(model.exec.clock.t), entry_boundary, host, _species(model, err))
end

# Design: §9.5, §13.4, D-221.
# Only a fail-fast carrier unwraps. A collected one has no single kind.
"""The cause a `StepError` carries for `err`."""
_species(::Model, err) = err
_species(::Model, err::DiagnosticError{<:Diagnostic}) = err.carried

# Design: §13.2, D-248.
function _species(model::Model, err::FieldError)
    cursor = model.exec.cursor
    cursor.comp == 0 && return err
    ci, family = cursor.comp, _fn_name(cursor.fn)
    comp_entry = model.deployment.build.structure.components[ci]
    comp, tier = comp_entry.instance, comp_entry.tier
    stage1_ports = tuple(model.deployment.build.outputs.components[ci].stage1...)
    # Reading the names invokes declarations, and a throw here would replace the
    # author's error, the cursor frame and the `StepError` with a frame of its own.
    legal_names, withheld, received = try
        (family === :guard || family === :handler ?
             event_bundle_names(comp) :
         family === :y_state ?
             bundle_names(y_state, comp, tier, stage1_ports) :
         family === :y_feedthrough ?
             bundle_names(y_feedthrough, comp, tier, stage1_ports) :
         family === :x_deriv || family === :s_update ?
             bundle_names(update_of(tier), comp, tier, stage1_ports) :
         return err),
        withheld_faces(comp), feedthrough_faces(comp, tier)
    catch                             # an interrupt too: the frame has already failed (D-441)
        return err
    end
    # By names, not by the exact type, since the runtime bundle's value types
    # differ from the probe's at a non-nominal activation (§5.2). A withheld
    # face matches the names of the `u` that `y_feedthrough` receives (§8.2).
    err.type <: NamedTuple || return err
    tier_name = tier === CONTINUOUS ? :continuous : :discrete
    fieldnames(err.type) == legal_names &&
        return BundleFieldError(path = comp_entry.path, family = String(family), tier = tier_name,
                                field = err.field, legal = collect(legal_names),
                                reason = bundle_read_reason(family, tier, withheld, err.field))
    (family === :y_feedthrough && :u in legal_names && err.field in withheld &&
     collect(fieldnames(err.type)) == received) || return err
    BundleFieldError(path = comp_entry.path, family = String(family), tier = tier_name,
                     field = err.field, legal = received, reason = :no_feedthrough)
end

# The take and the check both build the fingerprint here, since two spellings
# of it would let a restore pass silently.
function _fingerprint(model::Model)
    exec = model.exec
    layout = exec.act.layout
    Fingerprint(copy(layout.sizes),
                Symbol[f for (f, _) in layout.root_inputs],
                String[entry.path for entry in model.deployment.build.structure.components],
                Any[decl.x === nothing ? nothing : typeof(decl.x) for decl in exec.act.decls],
                Any[st === nothing ? nothing : typeof(st[]) for st in exec.sstores],
                Any[st === nothing ? nothing : typeof(st[]) for st in exec.mstores],
                sort!(Pair{Tuple{String,Symbol},Tuple{Any,Tuple}}[
                          key => (_port_type(addr), addr.offsets) for (key, addr) in layout.addr];
                      by = first),
                copy(exec.events.names))   # the priors' own index, empty off the nominal activation
end

# Design: §12.6, D-231, D-273, D-274, D-319, D-429, D-452.
"""
    checkpoint(model::Model{T}) -> ModelState{T}

Return the model's state at the [frame top](@ref g-frame) its clock rests on.

The state is a [`ModelState`](@ref), whose docstring lists its fields. The
[stores](@ref g-store) are copied by value. `checkpoint(sim)` wraps the same
state with the run's frame index and [boundary](@ref g-boundary) ordinal.

[`restore!`](@ref) puts it back, and [`overlay!`](@ref) writes a
[condition](@ref g-condition) onto a model at rest.

`checkpoint` is legal while the model is consistent, after [`init!`](@ref),
`overlay!` or a restore, until a throw inside its code. After an
`InterruptException` inside a frame the model is not consistent, as after any
other throw there. It is refused as `ServiceLifecycle` on a model that is not
consistent. It is refused as `CheckpointMidFrame` with the clock off a
frame top, naming the frame the clock sits inside. A frame abandoned at a
[localized](@ref g-localized) event time [`t*`](@ref g-t) leaves the clock
there.
"""
function checkpoint(model::Model{T}) where {T}
    _assert_at_rest(model, :checkpoint)
    exec = model.exec
    clock = exec.clock
    s = Any[st === nothing ? nothing : st[] for st in exec.sstores]
    m = Any[st === nothing ? nothing : st[] for st in exec.mstores]
    ModelState{T}(copy(exec.xbuf), s, m, capture_table(exec.table), copy(exec.events.prior),
                  checkpoint_stepper(model.stepper), clock.t, clock.t₀, model.deployment,
                  _fingerprint(model))
end

# Design: §12.6, §14, D-319, D-526, D-527.
"""Throw `ServiceLifecycle` unless `model` is consistent."""
function _assert_consistent(model::Model, op::Symbol)
    (@atomic :acquire model.consistent) || throw(DiagnosticError(ServiceLifecycle(
        op = op, status = :inconsistent, legal = [:consistent])))
    nothing
end

# Design: §12.6, D-274, D-429.
"""
Throw unless `model` is consistent with its clock on a frame top, and return
that frame.
"""
function _assert_at_rest(model::Model, op::Symbol)
    _assert_consistent(model, op)
    clock = model.exec.clock
    k = _frames_to(model.deployment, clock.t, clock.t₀)
    t_frame = _grid_time(model, k)
    clock.t == oftype(clock.t, t_frame) ||
        throw(DiagnosticError(CheckpointMidFrame(t = _seconds(clock.t), t_frame = t_frame,
                                                 frame = k)))
    k
end

# Design: §12.6, §12.7, D-254.
"""Collect into `diags` each fingerprint or deployment mismatch of `model_state`."""
function _check_checkpoint!(diags::Vector{Diagnostic}, model::Model, model_state::ModelState)
    target = _fingerprint(model)
    recorded = model_state.layout
    recorded.sizes == target.sizes ||
        push!(diags, CheckpointMismatch(what = :layout, name = :sizes,
                                        expected = recorded.sizes, found = target.sizes))
    recorded.paths == target.paths ||
        push!(diags, CheckpointMismatch(what = :layout, name = :paths,
                                        expected = recorded.paths, found = target.paths))
    recorded.root_faces == target.root_faces ||
        push!(diags, CheckpointMismatch(what = :root_input,
                                        expected = recorded.root_faces,
                                        found = target.root_faces))
    # the per-component types compare by index, which names the same component
    # only where the path lists agree
    if recorded.paths == target.paths
        for (i, path) in enumerate(target.paths)
            # the `x` type fixes the block's width and what each position holds
            recorded.xtypes[i] === target.xtypes[i] ||
                push!(diags, CheckpointMismatch(what = :layout, path = path, name = :x,
                                                expected = recorded.xtypes[i],
                                                found = target.xtypes[i]))
            recorded.stypes[i] === target.stypes[i] ||
                push!(diags, CheckpointMismatch(what = :layout, path = path, name = :s,
                                                expected = recorded.stypes[i],
                                                found = target.stypes[i]))
            recorded.mtypes[i] === target.mtypes[i] ||
                push!(diags, CheckpointMismatch(what = :layout, path = path, name = :m,
                                                expected = recorded.mtypes[i],
                                                found = target.mtypes[i]))
        end
        recorded.addrs == target.addrs || _check_addresses!(diags, recorded.addrs, target.addrs)
        recorded.events == target.events ||
            push!(diags, CheckpointMismatch(what = :layout, name = :events,
                                            expected = recorded.events, found = target.events))
    end
    model_state.deployment == model.deployment ||
        _walk_deployment!(diags, model_state.deployment, model.deployment)
    nothing
end

# Design: §12.6, D-319.
"""
Collect into `diags` an origin the clock's integers cannot carry or a clock off
its frame tops, and return the frame the state's clock sits inside.
"""
function _check_grid!(diags::Vector{Diagnostic}, model_state::ModelState)
    t, t₀, deployment = model_state.t, model_state.t₀, model_state.deployment
    # A hand-built state may carry an origin no door accepted (D-457).
    integers = _exact_or_nothing(() -> _clock_integers(t₀, deployment))
    if integers === nothing
        push!(diags, ArgumentInvalid(call = :restore!, reason = :range, argument = :t0,
                                     value = t₀))
        return 0
    end
    k = _frames_to(deployment, t, t₀)
    # the state's own origin on its lattice, as its clock wrote it (D-456)
    t_frame = _instant(integers..., k * deployment.lattice.frame)
    t == oftype(t, t_frame) ||
        push!(diags, CheckpointMidFrame(t = _seconds(t), t_frame = t_frame, frame = k))
    k
end

# Design: §12.6, D-318, D-319.
"""
    restore!(model::Model{T}, model_state::ModelState{T};
             hooks::FrameHooks = NoHooks()) -> Nothing

Restore a model state into the model, and settle the restored
[boundary](@ref g-boundary) through the hooks.

`restore!` puts back a state that [`checkpoint`](@ref) took. It copies the state
back, settles the restored boundary through `settled!(hooks)`, and writes the
model consistent last. No [boundary zero](@ref g-boundary-zero) runs. No
event [prior](@ref g-prior) resets either. The call accepts a model that is not
consistent, so a fresh model of the same deployment can take a state another
model produced.

A state whose [fingerprint](@ref g-fingerprint) or deployment does not match
this model is refused as `CheckpointMismatch`. One whose clock is off its own
grid is refused as `CheckpointMidFrame`. One built by hand, with an origin the
clock's integers cannot carry, is refused as `ArgumentInvalid`. All the
mismatches come in one throw before any write. A state taken at another scalar
type is refused as `CheckpointMismatch` too. A model claimed by a
[`Simulation`](@ref) is refused as `ArgumentInvalid`.

A throw inside the copy or the settling leaves the model not consistent and
arrives as a `StepError` with host `:restore`, an `InterruptException` included.
Its `boundary` is the frame the state's clock stands at.

# Keywords

- `hooks`: the [`FrameHooks`](@ref) the restored boundary settles through,
  [`NoHooks`](@ref) for a model stepped on its own.
"""
function restore!(model::Model{T}, model_state::ModelState{T};
                  hooks::FrameHooks = NoHooks()) where {T}
    _claimed_gate(model, hooks, :restore!)
    diags = Diagnostic[]
    _check_checkpoint!(diags, model, model_state)
    _check_grid!(diags, model_state)
    isempty(diags) || throw(DiagnosticError(diags))
    _restore_state!(model, model_state; hooks)
end

# Design: D-319.
restore!(::Model{T}, ::ModelState{S}; kw...) where {T,S} =
    throw(DiagnosticError(CheckpointMismatch(what = :scalar, expected = S, found = T)))

# Design: D-318, D-319, D-452, D-527, D-534.
# Ungated, and it trusts the state's grid, so a caller runs the door's checks
# first. The stepper's state goes back with no discontinuity notice, so the next
# step proposes what the original's did.
function _restore_state!(model::Model, model_state::ModelState; hooks::FrameHooks = NoHooks())
    k = _frames_to(model_state.deployment, model_state.t, model_state.t₀)
    @atomic :release model.consistent = false   # the door's first write (D-527)
    _hosted(model, k, :restore) do model      # a restore runs no component
        _phase!(model.exec.cursor, :restore)
        _restore_state!(model.exec, model_state)
        restore_stepper!(model.stepper, model_state.stepper)
        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)
    end
    @atomic :release model.consistent = true
    nothing
end
