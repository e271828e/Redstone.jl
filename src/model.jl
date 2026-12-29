# The model layer (§9.2, §12.6, D-317): a deployment materialized at one
# scalar, and what is done to it with no simulation around it. It holds the
# step's hooks, the doors, evaluation, the boundaries, the stepper seam's
# framework side, the reads, the `StepError` constructor and the checkpoint's
# model half. Every write of a model's `consistent` lives here, in the doors and
# in `_hosted`, which step.jl, trim.jl and linearize.jl call too.

# Design: §10.5, §12.6, D-445, D-577, D-581.
# Each step advances it, and only a door sets the clock from outside, so only
# `init!` and `restore!` recover it (see `_place!`).
"""
Where the clock stands in the schedule, in a span between two due instants, which has ended
once `i` passes `steps`.
"""
mutable struct Position
    const bound::Rational{Int}   # `h_max` in units, or the longest span (see `_grid`)
    start::Int                   # the span's ends, in units from the origin
    due::Int
    steps::Int                   # its equal steps, 1 under an adaptive method
    i::Int                       # the step that ends next
    t_due::Float64               # an adaptive method's alone, `Inf` with nothing due
end

# Design: §9.1, §9.2, §9.4, §9.5, §9.7, §11.8, §12.1, §12.6, §14.3, Appendix C,
# D-254, D-256, D-317, D-318, D-320, D-527, D-534.
"""
    Model(deployment::Deployment, ::Type{T} = Float64; chunk_size = 16) -> Model{T}
    Model(build::Build, ::Type{T} = Float64; h_max, Δt_base = nothing,
          h_min = nothing, h_max_start = nothing, algorithm = RK4(),
          firing_budget = 4, localization_reltol = nothing, localization_abstol = nothing,
          localization_budget = 8, attempt_budget = 7, chunk_size = 16) -> Model{T}
    Model(root::AbstractComponent, ::Type{T} = Float64; h_max,
          Δt_base = nothing, h_min = nothing, h_max_start = nothing,
          algorithm = RK4(), firing_budget = 4, localization_reltol = nothing,
          localization_abstol = nothing, localization_budget = 8,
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
there. [`h_max`](@ref g-h_max) is required, as for [`Deployment`](@ref).

A larger `chunk_size` runs a model of many cheap [components](@ref g-component)
faster, and may compile for longer at the first run. It never changes the
trajectory. One that is not an integer of at least 1 is refused as
`ArgumentInvalid`.

A model holds eleven values, each a field.

- `deployment`: the deployment it materializes, and through it the build.
- `executor`: the executor this model owns, with its buffers.
- `stepper`: the integration method bound from the deployment's algorithm, with
  its own working buffers.
- `position`: where the clock stands between two [due](@ref g-due) instants.
- `step_diag`: the model's own
  [diagnostic cell](@ref g-diagnostic-cell), where the
  [chattering](@ref g-chattering), [firing-budget](@ref g-firing-budget),
  `StepFloor` and `NonfinitePartial` reports go.
- `consistent`: whether the [stores](@ref g-store) hold a settled
  [boundary](@ref g-boundary).
- `claimed`: whether a `Simulation` has taken the model.
- `steps`: the [steps](@ref g-step) taken since the call that last set the
  state.
- `floor_step`: the last of `steps` that took a substep at the
  [floor](@ref g-floor).
- `partial_steps`: for each scalar of the state, the last of `steps` whose
  derivative had a partial that is not finite.
- `fresh`: whether the stage the integrator evaluates next may read the table
  the last boundary left, set by the step alone and cleared by that stage.

`consistent` is `false` until [boundary zero](@ref g-boundary-zero) completes,
and `true` once it has completed, a state has been restored or an overlay has
settled. Any throw inside the model's code makes it `false` again, whether in a
step, `init!`'s boundary zero, `overlay!`'s settling or a
restore, an `InterruptException` included. Only the model's own calls write it.

`claimed` is set once a `Simulation` takes the model and is never cleared. A
simulation owns its model and never shares it. The model's own calls that write,
such as [`init!`](@ref), [`step!`](@ref), [`restore!`](@ref),
[`overlay!`](@ref) and [`trim!`](@ref), refuse a claimed model as
`ArgumentInvalid`.

# Keywords

- `chunk_size`: the most calls of component functions that compile into one body,
  an integer of at least 1.

See also [`Deployment`](@ref), [`Simulation`](@ref), [`init!`](@ref),
[`step!`](@ref).
"""
mutable struct Model{T,E<:Executor{T},S}
    const deployment::Deployment
    const executor::E
    const stepper::S   # the seam's backend (§10.2), `nothing` on a service's scratch
    const position::Position
    const step_diag::DiagCell
    @atomic consistent::Bool
    @atomic claimed::Bool
    steps::Int   # since the last door; `step!(sim)` counts by it, and an episode is told by it
    floor_step::Int   # the last step with a substep at the floor, `NO_STEP` for none (§10.2, D-460)
    const partial_steps::Vector{Int}   # as `floor_step`, for a partial read as zero, per state scalar
    fresh::Bool   # the next stage's table is the last boundary's (§10.3, D-447)
end

# Design: D-320.
_embeds_float64(::Type{Float64}) = true  # COV_EXCL_LINE
_embeds_float64(::Type{ForwardDiff.Dual{Tag,V,N}}) where {Tag,V,N} = _embeds_float64(V)
_embeds_float64(::Type) = false  # COV_EXCL_LINE

# Design: Appendix C, D-256, D-534.
function Model(deployment::Deployment, ::Type{T} = Float64; chunk_size = 16) where {T}
    _embeds_float64(T) || refuse(ArgumentInvalid(call = :Model, reason = :scalar, argument = :T,
        value = T, text =
        "`Model` at scalar `$T` — a model admits `Float64`, the nominal " *
        "scalar, or a `ForwardDiff.Dual` over it, into which `Float64` embeds exactly; any " *
        "other scalar would round every pinned value at the wire it crosses " *
        "(§9.2, §9.5, D-320)"))
    _is_count(chunk_size) ||
        refuse(Diagnostic[_out_of_range(:Model, :chunk_size, chunk_size,
            "`chunk_size` must be an integer ≥ 1 within `Int` — the executor's unroll width, which " *
            "never moves the trajectory — got", "§9.7")])
    _materialize(deployment, T, Int(chunk_size), deployment.algorithm)
end

# Design: §9.2, §10.2, D-442, D-534.
"""
A model of `deployment` at `T` with a zero origin, its stepper bound from
`algorithm`, or none for `nothing`.
"""
function _materialize(deployment::Deployment, ::Type{T}, chunk_size::Int, algorithm) where {T}
    executor = compile(deployment.build, activation(deployment.build, T), deployment.schedule;
                       chunk_size)
    _set_origin!(executor.clock, 0//1, deployment)   # a zero origin until `init!` (D-457)
    stepper = algorithm === nothing ? nothing : bind_stepper(algorithm, deployment, executor)
    Model{T,typeof(executor),typeof(stepper)}(deployment, executor, stepper,
                                              Position(_grid(deployment).bound, 0, 0, 1, 1, Inf),
                                              DiagCell(EMPTY_DIAG), false, false, 0, NO_STEP,
                                              fill(NO_STEP, length(executor.xbuf)), false)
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

The scalar that [`trim!`](@ref) and [`linearize`](@ref) evaluate a model at, and
[`Rodas5P`](@ref) its Jacobian, the concrete `ForwardDiff.Dual{ServiceTag,Float64,8}`.

Its eight partials carry the derivatives along eight directions, the decisions
of a trim, the [taps](@ref g-taps) of a linearization, or the states and the time
of `Rodas5P`'s Jacobian. A call with more directions evaluates once per eight. A
build that lists it, as in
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

"""`value` with a unit partial in `slot`, or with none where `slot` is outside the width."""
@inline _seed_slot(::Type{D}, value::T, slot::Int) where {Tag,T,W,D<:ForwardDiff.Dual{Tag,T,W}} =
    D(value, ForwardDiff.Partials(ntuple(j -> j == slot ? one(T) : zero(T), Val(W))))

"""The seed of `value` as direction `k` of a pass over `group`, constant outside it."""
_seed(value::Float64, k::Int, group) =
    _seed_slot(ServiceDual, value, k in group ? k - first(group) + 1 : 0)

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
    _materialize(model.deployment, T, model.executor.chunk_size, nothing)

# Design: §13.4, §14.6, §14.8, §14.10, D-213, D-319.
"""
A nominal scratch at `condition` and `origin` with its establishing round run,
`op` the call its refusals name and `host` the host of its throws.
"""
function _established(model::Model, @nospecialize(condition), origin::Rational{Int}, op::Symbol,
                      host::Symbol)
    nominal = _scratch(model, Float64)
    _set_origin!(nominal.executor.clock, origin, model.deployment)
    _establish_condition!(nominal.executor, condition, model.deployment.build, op)
    _hosted(_establishment_round!, nominal, host)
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
    executor, source = seeded.executor, nominal.executor
    copyto!(executor.xbuf, source.xbuf)
    _write_stores!(executor, _held_values(source))
    for face in build.structure.root_inputs
        _copy_cell!(executor, source, ("", face))
    end
    _establish_frozen!(executor, source, build)
    _set_origin!(executor.clock, source.clock.t₀, nominal.deployment)
    executor.clock.t = source.clock.t
    seeded
end

_copy_cell!(executor::Executor, source::Executor, key::Tuple{String,Symbol}) =
    scatter_cell!(executor.table, executor.act.layout.addr[key],
                  gather_cell(source.table, source.act.layout.addr[key]))

# Design: §9.4, §14.3, D-213.
# A discrete producer's cells are pinned `Float64` at every activation, so this
# copies values. A continuous consumer embeds the zero partials as it reads.
function _establish_frozen!(seeded_executor::Executor{T}, nominal_executor::Executor, build::Build) where {T}
    for (ci, entry) in enumerate(build.structure.components)
        _frozen(entry.tier, T) || continue
        path = entry.path
        for name in _ports(build.outputs.components[ci])
            _copy_cell!(seeded_executor, nominal_executor, (path, name))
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
    executor = model.executor
    nominal = _scratch(model, Float64)
    nominal_executor = nominal.executor
    map!(drop_partials, nominal_executor.xbuf, executor.xbuf)
    _write_stores!(nominal_executor, _held_values(executor))
    for face in build.structure.root_inputs
        addr = nominal_executor.act.layout.addr[("", face)]
        value = gather_cell(executor.table, executor.act.layout.addr[("", face)])
        scatter_cell!(nominal_executor.table, addr, _embed(_port_type(addr), value, drop_partials))
    end
    _set_origin!(nominal_executor.clock, origin, model.deployment)
    _hosted(nominal, :boundary_zero) do nominal
        # the phases boundary zero's own projection and round stand at (§13.4)
        _phase!(nominal.executor.cursor, :project)
        _walk(nominal.executor.events.projections)
        _establishment_round!(nominal)
    end
    _establish_frozen!(executor, nominal_executor, build)
end

# Design: §10.2, §10.3, §10.4, §11.2, D-317, D-445, D-447, D-452, D-577.
# Nothing enforces that `settled!` writes nothing into the model, and the fresh
# table after a boundary rests on it.
"""
    StepHooks

The abstract type of the hooks a model's [step](@ref g-step) calls at its start
and at each settled [boundary](@ref g-boundary).

[`step!`](@ref) takes one `StepHooks` value, as do the model's
[`init!`](@ref), [`restore!`](@ref) and [`overlay!`](@ref), and calls two
functions on it.

- [`step_start!`](@ref) runs first, before the step touches any state. It is
  where external inputs arrive. It returns whether it wrote a value into the
  model, as a `Bool`.
- [`settled!`](@ref) runs at every settled boundary before integration resumes.
  Those boundaries are each step's end, each [localized](@ref g-localized) event
  time [`t*`](@ref g-t) inside one,
  [boundary zero](@ref g-boundary-zero) under `init!`, and the boundary
  `overlay!` or `restore!` settles. It reads the settled boundary and writes
  nothing into the model. It returns whether to end the run there,
  and `step!` returns that value.

A subtype defines a method of each. Every boundary publishes before integration
resumes, so a subtype that publishes [snapshots](@ref g-snapshot) does it in
`settled!`. That method writes neither a [store](@ref g-store), a
[root input](@ref g-root-input) nor the [signal table](@ref g-signal-table),
since the next stage reads the table the boundary left. A hook
that writes into the model does so in `step_start!` and returns `true`. That
tells the integration method that its next step starts at a discontinuity,
which an adaptive method may act on. [`NoHooks`](@ref) does nothing and never
ends a run, for a model stepped on its own. A [`Simulation`](@ref) passes hooks
of its own, which apply the staged input [batches](@ref g-batch) at the step's
start and publish a snapshot at each settled boundary.
"""
abstract type StepHooks end

# Design: D-317.
"""
    NoHooks() -> NoHooks

The hooks of a model stepped on its own, which do nothing and never end a run.

`NoHooks()` is the default `hooks` of [`step!`](@ref) and of the model's
[`init!`](@ref), [`restore!`](@ref) and [`overlay!`](@ref). Its
[`step_start!`](@ref) does nothing and its [`settled!`](@ref) returns `false`,
so a [step](@ref g-step) taken with it always runs to its end and publishes
nothing. See [`StepHooks`](@ref) for what hooks do.
"""
struct NoHooks <: StepHooks end

# Design: §10.4, §13.4, D-317.
"""
    step_start!(::NoHooks) -> Bool

Do nothing at the start of a model's [step](@ref g-step), before it touches any
state, and return `false`.

A model stepped on its own takes no staged inputs, so its step starts from the
state as it stands and the hook writes nothing. See [`StepHooks`](@ref) for the
contract every method keeps, and [`settled!`](@ref) for the other hook.
"""
step_start!(::NoHooks) = false  # COV_EXCL_LINE

# Design: §10.3, §10.4, §13.4, D-317, D-447.
"""
    settled!(::NoHooks) -> Bool

Publish nothing at a settled [boundary](@ref g-boundary) of a model's
[step](@ref g-step), and return `false`.

A model stepped on its own publishes no [snapshot](@ref g-snapshot), and
[`step!`](@ref) runs every step to its end. Like every `settled!` method, it
writes nothing into the model, since the next stage reads the table the boundary
left. See [`StepHooks`](@ref) for the contract every method keeps, and
[`step_start!`](@ref) for the other hook.
"""
settled!(::NoHooks) = false  # COV_EXCL_LINE

# Design: D-318.
# The doors call it first, `step!` and `trim!` too, never a stepping
# primitive. The `LoopHooks` method in sim.jl returns `nothing`, so dispatch
# compiles the check away on the loop's path.
"""Throw `ArgumentInvalid` if `model` is claimed and the hooks are not its simulation's."""
_claimed_gate(model::Model, ::StepHooks, call::Symbol) =
    (@atomic :acquire model.claimed) && refuse(_claimed(call))

@noinline _claimed(call::Symbol) =
    ArgumentInvalid(call = call, reason = :claimed, argument = :model, text =
        call === :Simulation ?
        "`Simulation` was given a model that already belongs to a simulation, and a " *
        "model is never shared — build another `Model` from the same deployment " *
        "(§9.2, D-318)" :
        "`$call` was called on a model that belongs to a simulation, and its " *
        "doors are the simulation's — call `$call` on the simulation (§9.2, D-318)")

# Design: §9.4, §13.4, §14.3, §14.5, §14.6, D-223, D-317, D-441, D-481, D-527.
"""
    init!(model::Model, condition = set(); t0 = 0,
          hooks::StepHooks = NoHooks()) -> Nothing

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

`t0` is held exact, so `-3//10` is the decimal and `-0.3` the float nearest it.
It is refused as `ArgumentInvalid` if not finite, if `Rational{Int}` cannot hold
it exactly, as for `1e-4`, or if the clock's exact integers cannot count to the
first [due instant](@ref g-due-instant) from it.

The condition resolves, and its root inputs are checked, before any write. A
condition that does not resolve against the build is refused as
`ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`, and a root input it leaves without a value as
`UninitializedInputs`. A model claimed by a [`Simulation`](@ref) is refused as
`ArgumentInvalid`.

A second method takes the condition already resolved, and serves the
simulation's own `init!`.

A throw inside boundary zero arrives as a `StepError` at `t0`, with host
`:boundary_zero`, an `InterruptException` included. It leaves the model not
consistent. A throw from `settled!(hooks)` propagates as it is, the model left
not consistent.

# Keywords

- `t0`: the start time, a `Rational{Int}`, an integer or a float at its exact
  value.
- `hooks`: the [`StepHooks`](@ref) boundary zero settles through,
  [`NoHooks`](@ref) for a model stepped on its own.
"""
function init!(model::Model{T}, condition = set(); kw...) where {T}
    _claimed_gate(model, get(kw, :hooks, NoHooks()), :init!)       # the claim is said first (D-318)
    plan = resolve_condition(condition, model.deployment.build, T)   # both refusals precede every write
    assert_total(plan, model.deployment.build.structure, :init!)     # (§14.6): all-or-nothing
    init!(model, plan; kw...)
end

function init!(model::Model{T}, plan::ConditionPlan; t0 = 0,
               hooks::StepHooks = NoHooks()) where {T}
    _claimed_gate(model, hooks, :init!)
    origin = _origin(:init!, t0, model.deployment)
    executor = model.executor
    @atomic :release model.consistent = false   # the door's first write (D-527)
    establish_defaults!(executor.xbuf, executor.sstores, executor.mstores,
                        model.deployment.build.structure.components,
                        activation(model.deployment.build, T).decls)   # D-063's reset
    _apply_plan!(model, plan)
    # the origin exact, and the clock the float nearest it in the model's scalar (D-260, D-457, D-458)
    _set_origin!(executor.clock, origin, model.deployment)
    _place!(model)
    _reset_steps!(model)
    fill!(executor.events.prior, false)   # every prior not-holding (§10.6)
    # the stepper's carried state as bound, so the run is a function of the condition (D-452)
    reset_stepper!(model.stepper)
    _establish_frozen!(model, origin)   # a non-nominal scalar's frozen cells, hosted on its scratch (D-481)
    _hosted(boundary_zero!, model, :boundary_zero)
    settled!(hooks)                   # the boundary-zero snapshot (§11.2, §14.5)
    @atomic :release model.consistent = true   # boundary zero completed (D-317)
    nothing
end

_no_origin(call::Symbol, @nospecialize(t0)) = _out_of_range(call, :t0, t0,
    "`t0` must be an exact time — an integer, a rational or a finite float at its exact " *
    "value — from which the clock's exact integers can count to the first due instant — " *
    "the grid's origin — got", "§10.5, §14.5")

# Design: D-457.
"""`t0` at its exact value as a `Rational{Int}`, or `nothing` where it has none."""
_exact_origin(t0::Union{Integer,Rational{<:Integer}}) = isfinite(t0) ? Rational{Int}(t0) : nothing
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
the clock's integers cannot count to the first due instant from it.
"""
function _origin(call::Symbol, t0, deployment::Deployment)
    # (see `_as_type`)
    origin = _exact_or_nothing(() -> invokelatest(_exact_origin, t0)::Union{Nothing,Rational{Int}})
    origin !== nothing && _counts_a_span(_clock_at(origin, deployment), deployment) ||
        refuse(_no_origin(call, t0))
    origin
end

# Design: §10.5, D-457.
"""A clock at boundary zero of a run of `deployment` from `t₀`."""
function _clock_at(t₀::Rational{Int}, deployment::Deployment)
    clock = Clock{Float64}()
    _set_origin!(clock, t₀, deployment)
    clock
end
_counts_a_span(clock::Clock, deployment::Deployment) =
    (isempty(deployment.schedule.rows) ? 1 : _next_due(deployment.schedule.rows, 0)) ≤
        clock.last_position

# Design: §10.2, §10.4, §10.6, D-583.
"""Count the steps from 0 and forget every episode, for a door."""
function _reset_steps!(model::Model)
    model.steps, model.floor_step = 0, NO_STEP
    fill!(model.partial_steps, NO_STEP)
    fill!(model.executor.events.spent, NO_STEP)
    fill!(model.executor.events.unlocalized, NO_STEP)
    nothing
end

# Design: §12.6, §14.1, §14.3, D-273, D-429, D-445, D-527.
"""
    overlay!(model::Model, condition = set();
             hooks::StepHooks = NoHooks()) -> Nothing

Write a [condition](@ref g-condition) onto the model's state at rest, and settle
the result through the hooks.

The condition overwrites the [stores](@ref g-store) it names. Every other store,
the clock and the event [priors](@ref g-prior) are kept. A partial store
[entry](@ref g-entry) merges onto the current store rather than the declared
default.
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

`overlay!` needs what [`checkpoint`](@ref) needs, the model consistent.
Otherwise it is refused as `ServiceLifecycle`. The condition resolves against the
build with [`init!`](@ref)'s diagnostics, so one that does not resolve is
refused as `ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`. A model claimed by a [`Simulation`](@ref) is refused as
`ArgumentInvalid`.

A second method takes the condition already resolved, and serves the
simulation's own `overlay!`.

A throw inside the settling, an `InterruptException` included, arrives as a
`StepError` with host `:overlay`. It leaves the
model not consistent, with the stores partly written as a failed
[boundary zero](@ref g-boundary-zero) leaves them. A throw from
`settled!(hooks)` propagates as it is, the model left not consistent.

# Keywords

- `hooks`: the [`StepHooks`](@ref) the settled boundary goes through,
  [`NoHooks`](@ref) for a model stepped on its own.
"""
function overlay!(model::Model{T}, condition = set(); kw...) where {T}
    _claimed_gate(model, get(kw, :hooks, NoHooks()), :overlay!)
    _assert_consistent(model, :overlay!)   # the stores are the merge base, so the gate precedes the resolve
    plan = resolve_condition(condition, model.deployment.build, T;
                             base = _held_stores(model.executor))
    overlay!(model, plan; kw...)
end

# A plan carries the merge base it was resolved with, so one resolved with the
# default `base` merges a partial store entry onto the declared default.
function overlay!(model::Model, plan::ConditionPlan; hooks::StepHooks = NoHooks())
    _claimed_gate(model, hooks, :overlay!)
    _assert_consistent(model, :overlay!)
    @atomic :release model.consistent = false   # the door's first write (D-527)
    _apply_plan!(model, plan)
    discontinuity!(model.stepper)       # the overlaid state is a discontinuity (D-452)
    _reset_steps!(model)
    _hosted(offtick_boundary!, model, :overlay)   # the settling: the empty due set
    settled!(hooks)                   # the overlay boundary's snapshot (§11.2, §12.6)
    @atomic :release model.consistent = true
    nothing
end

# Design: §14.1, D-429.
"""The value component `ci`'s store `:s` or `:m` holds at rest, as a merge base."""
_held_stores(executor::Executor) = (store, ci) -> _store_refs(executor, store)[ci][]

# Design: D-318.
apply!(model::Model, plan::ConditionPlan) =
    (_claimed_gate(model, NoHooks(), :apply!); _apply_plan!(model, plan))
_apply_plan!(model::Model, plan::ConditionPlan) = apply!(model.executor, plan)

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
function phase_bodies(model::Model)
    (; bodies, events) = model.executor
    entries(chunks) = [(entry, chunk.buffers) for chunk in chunks for entry in chunk.entries]
    event_bodies = Dict{Tuple{String,Symbol},NamedTuple}(
        name => (guard = _entry_body(guard..., identity), handler = _entry_body(handler...))
        for (name, guard, handler) in zip(events.names, entries(events.guards),
                                          entries(events.handlers)))
    projection_bodies = Dict{String,Function}(
        entry.path => _entry_body(entry, buffers) for (entry, buffers) in entries(events.projections))
    (; bodies..., events = event_bodies, projections = projection_bodies)
end

# --- the clock's origin (§10.5) --------------------------------------------------

_grid(deployment::Deployment) =
    _grid(deployment.h_max, deployment.Δt_base, deployment.schedule.rows,
          proposes(deployment.algorithm)::Bool)::NamedTuple

# Design: §10.5, D-457, D-458, D-572.
# Boundary zero's clock goes through `_instant` (see `_origin_clock`).
"""Put `clock` at the origin `t₀` of a run of `deployment`, with the limit of its integers."""
function _set_origin!(clock::Clock{T}, t₀::Rational{Int}, deployment::Deployment) where {T}
    (; unit, steps, period) = _grid(deployment)
    (clock.origin, clock.unit, clock.scale) = _grid_integers(t₀, unit)
    clock.last_position = _last_position(steps, period, clock.origin, clock.unit)
    clock.t₀ = t₀
    clock.t = T(_instant(clock, 0))
    nothing
end

# --- evaluation ---------------------------------------------------------------

# Design: §5.3.
"""Run one RHS evaluation, leaving `ẋbuf` the derivative of whatever `xbuf` holds."""
@inline function evaluate!(executor::Executor)
    executor.cursor.index += 1      # §13.4: the stage ordinal counts RHS evaluations,
    executor.bodies.sweep_1()       # so the backends stay untouched
    executor.bodies.sweep_2()
    executor.bodies.rhs()
    nothing
end

# Design: §10.3, D-447.
@inline function evaluate!(model::Model)
    model.fresh || return evaluate!(model.executor)
    model.fresh = false
    model.executor.cursor.index += 1
    model.executor.bodies.rhs()
    nothing
end

# Design: §5.3, §6.3, §10.2, §10.5, §10.6, §11.8, §14.5, D-185, D-205, D-317,
# D-429, D-445, D-452.
"""
Run the boundary routine at `tick`, a base-tick index, `OFF_TICK` where nothing
is due, or `ESTABLISH` at boundary zero.
"""
function boundary!(model::Model, tick::Int)
    executor = model.executor
    _phase!(executor.cursor, :project)
    _walk(executor.events.projections)
    fired = event_phase!(model, tick)
    if tick != OFF_TICK
        _phase!(executor.cursor, :ticks)
        executor.bodies.ticks(tick == ESTABLISH ? 0 : tick)
    end
    (fired || tick != OFF_TICK) && discontinuity!(model.stepper)
    nothing
end

# Design: §10.5, D-185.
offtick_boundary!(model::Model) = boundary!(model, OFF_TICK)

# Design: §6.3, §9.4, §13.4, §14.5, §14.6, D-205, D-223, D-274, D-317, D-481.
# Never called bare. `init!` hosts it, after its nominal half has established
# the frozen cells, which no entry here writes.
boundary_zero!(model::Model) = boundary!(model, ESTABLISH)

# Design: §10.6, §14.5, D-205.
@inline function _round!(model::Model, tick::Int)
    (; sweep_1, sweep_2) = model.executor.bodies
    tick == OFF_TICK ? (sweep_1(); sweep_2()) : (sweep_1(tick); sweep_2(tick))
    nothing
end

# Design: §14.5, §14.8, D-205, D-213, D-481.
@inline _establishment_round!(model::Model) =
    (_phase!(model.executor.cursor, :round, 1); _round!(model, ESTABLISH); nothing)

# Design: §10.6, D-191, D-452, D-583.
# The first round runs even with no events, since it is the boundary sweep.
"""Run the event phase to quiescence and return whether any handler fired."""
function event_phase!(model::Model, tick::Int)
    events, cursor = model.executor.events, model.executor.cursor
    _phase!(cursor, :round, 1)       # §13.4: the boundary sweep is round 1, and the guard
    _round!(model, tick)            # walk and the fire walk of a round carry its index
    n_events = length(events.prior)
    n_events == 0 && return false
    fired = false
    copyto!(events.last, events.prior)
    fill!(events.count, 0)
    budget = model.deployment.firing_budget
    while true
        _walk(events.guards)
        fill!(events.comp_fired, false)
        any_fired = false
        for i in 1:n_events
            edge = !events.last[i] && events.now[i]
            eligible = edge && events.count[i] < budget
            if edge && !eligible && _opens_episode!(events.spent, i, model.steps)
                (path, name) = events.names[i]
                # the model's own cell (§11.8, D-317): folded at the next step's start
                report_cell!(model.step_diag,
                             FiringBudget(path, name, _seconds(model.executor.clock.t), budget,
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
        _walk(events.handlers)
        cursor.index += 1
        _round!(model, tick)
    end
    copyto!(events.prior, events.last)
    fired
end

# --- the stepper seam, framework side (§10.2, D-452) ----------------------------

# Design: §10.2, §10.3, §13.4, D-157, D-447, D-452, D-460.
# A rejected attempt leaves its stages in the table, so the next one sweeps.
# The attempt after the budget's last takes the floor's length, which
# `_at_floor` accepts, so a substep makes at most `attempt_budget + 1` attempts.
"""
Take a substep from the clock, first of length `h` to `t_end` and on a retry shaped toward
`t_limit`, and return the accepted length and end.
"""
@inline function integrate_substep!(model::Model, h, t_end, t_limit)
    executor = model.executor
    cursor, clock = executor.cursor, executor.clock
    t = clock.t
    # a model with no continuous state attempts no step (D-156)
    if isempty(executor.xbuf)
        _phase!(cursor, :integrate)
        clock.t = t + h
        return h, t_end
    end
    attempt = 0
    while true
        attempt += 1
        _phase!(cursor, :integrate)     # §13.4: `evaluate!` counts the stages from here
        cursor.attempt = attempt
        accepted = attempt!(model.stepper, model, h)
        # no shorter step is allowed, so the floor's attempt is taken (D-460)
        accepted || (_at_floor(model, h, t, t_limit) &&
                     (accepted = _report_floor!(model, t, h, attempt, :rejected)))
        if accepted
            clock.t = t + h
            xnext = end_point(model.stepper)
            _check_finite!(model, xnext)
            copyto!(executor.xbuf, xnext)
            return h, t_end
        end
        copyto!(executor.xbuf, first(start_point(model.stepper)))
        clock.t = t
        if attempt == model.deployment.attempt_budget
            (h, t_end) = _shaped(model, Float64(model.deployment.h_min), t, t_limit)
            _report_floor!(model, t, h, attempt, :budget)
        else
            (h, t_end) = _shaped(model, propose(model.stepper), t, t_limit)
        end
    end
end

# Design: §10.2, §13.4, D-579, D-590.
# No first step is shorter than `h_min` unless it is cut itself, so a probe within it
# is cut by no instant that leaves the first step whole. A longer one would let `t_end`
# change that step, or pass `t_end` (D-579).
"""
Have the backend set the run's first proposal, no longer than `h_max_start`, and put the
substep's start at the clock back.
"""
@noinline function _start_stepper!(model::Model, t_limit, land_at::Float64)
    (; executor, stepper, deployment) = model
    # a model with no continuous state attempts no step (D-156)
    isempty(executor.xbuf) && return nothing
    (; clock) = executor
    t = clock.t
    # a shorter probe can round onto `t`, and `land_at` never cuts one of an ulp (see `_reached`)
    ulp = eps(_seconds(t))
    reach = min(max(Float64(deployment.h_min), ulp), _seconds(t_limit - t))
    _crosses(clock, t + reach, land_at) && (reach = land_at - _seconds(t))
    _phase!(executor.cursor, :start)     # §13.4: `evaluate!` counts the evaluations from here
    start!(stepper, model, reach, Float64(deployment.h_max_start))
    copyto!(executor.xbuf, first(start_point(stepper)))
    clock.t = t
    nothing
end

# Design: §10.2, §10.4, §10.5, D-460, D-578.
# A `NaN` proposal is refused here, since the clamp would read it as the whole
# remainder. A length too short to advance the clock passes, and the loop refuses
# it at the substep's end.
"""
The length and the end of a substep from `t`, shaped from the backend's `proposal`
toward `t_limit`, `Inf` where nothing is due.
"""
@inline function _shaped(model::Model, proposal::Float64, t, t_limit)
    isnan(proposal) && _refuse_nan_proposal(model, proposal, t)   # the throw is the cold path
    remaining = t_limit - t
    steps = _shaped_steps(model, proposal, t, t_limit)
    steps == 1 && return remaining, t_limit
    h = isinf(steps) ? oftype(remaining, _clamped(model, proposal)) : remaining / steps
    h, t + h
end

"""The backend's `proposal` kept between `h_min` and `h_max`."""
@inline _clamped(model::Model, proposal::Float64) =
    max(min(proposal, Float64(model.deployment.h_max)), Float64(model.deployment.h_min))

# The slack makes a constant proposal that divides the distance take its count
# and no step more. The counts stay floats, so no distance overflows them.
"""
The step count `_shaped` divides by, as a float, `Inf` toward no limit and with a
`NaN` proposal passed through.
"""
@inline function _shaped_steps(model::Model, proposal::Float64, t, t_limit)
    r = _seconds(t_limit - t)
    isinf(r) && return Inf
    cap = _clamped(model, proposal)
    slack = _slack(_seconds(t), _seconds(t_limit))
    floor_steps = max(1.0, floor((r + slack) / Float64(model.deployment.h_min)))
    cap ≥ r ? 1.0 : max(1.0, min(ceil((r - slack) / cap), floor_steps))
end

# Design: D-460, D-578.
# A step cut at `land_at` can be shorter than the floor's.
"""Whether no length shorter than `h` is allowed from `t` toward `t_limit`."""
@inline function _at_floor(model::Model, h, t, t_limit)
    h_min = Float64(model.deployment.h_min)
    steps = _shaped_steps(model, h_min, t, t_limit)
    _seconds(h) ≤ (isinf(steps) ? h_min : _seconds((t_limit - t) / steps))
end

# Design: §11.8, D-460, D-583.
"""
File the floor's warning where the step opens an episode, and return `true` as
the acceptance.
"""
@noinline function _report_floor!(model::Model, t, h, attempts::Int, reason::Symbol)
    opens = model.floor_step < model.steps - 1       # as `_opens_episode!`, for the model
    model.floor_step = model.steps
    opens && report_cell!(model.step_diag, StepFloor(_seconds(t), _seconds(h),
                                                     Float64(model.deployment.h_min), attempts, reason))
    true
end

# Design: §13.4, D-502.
@noinline function _refuse_nan_proposal(model::Model, proposal, t)
    _phase!(model.executor.cursor, :integrate)
    throw(InternalInvariant(
        "the backend proposed a step of $proposal s at t = $(_seconds(t)) s, which is not " *
        "a number (§10.2)"))
end

# Design: §13.4, D-157.
@inline function _check_finite!(model::Model, x::Vector)
    @inbounds for i in eachindex(x)
        isfinite(x[i]) || _nonfinite(model, x, i)   # the throw is the cold path
    end
    nothing
end

# Design: D-317.
# Thrown as a fail-fast `DiagnosticError`, which `_species` unwraps into the
# `StepError`'s `cause`.
@noinline function _nonfinite(model::Model, x::Vector, flat_index::Int)
    (; cursor, clock) = model.executor
    # The phase and the attempt stay the integrate's, but the sweep is the framework's own
    # act between the stages and the commit, so it has no function and no ordinal.
    cursor.comp, cursor.fn, cursor.index = _state_owner(model, flat_index), FN_NONE, 0
    (path, leaf) = _state_leaf(model, flat_index)
    refuse(NonfiniteState(; path, leaf, value = x[flat_index], t = _seconds(clock.t)))
end

"""The index of the component that owns the state's scalar `flat_index`."""
_state_owner(model::Model, flat_index::Int) =
    findfirst(b -> flat_index in b, model.executor.act.layout.xblocks)::Int

"""The path and the leaf's name of the state's scalar `flat_index`."""
function _state_leaf(model::Model, flat_index::Int)
    (; decls, layout) = model.executor.act
    owner = _state_owner(model, flat_index)
    declared = decls[owner].x
    x_leaf_names = _leaf_names!(String[], typeof(declared), declared isa NamedTuple ? "" : "x")
    model.deployment.build.structure.components[owner].path,
        x_leaf_names[flat_index - first(layout.xblocks[owner]) + 1]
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
    signal(model::Model, path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> Any
    signal(sim::Simulation, path::AbstractString, leaf::Union{Symbol,AbstractString} = "") -> Any

Return a [signal](@ref g-signal)'s current value in the model's
[signal table](@ref g-signal-table).

`path` names a [component](@ref g-component), and `leaf` is a
[leaf address](@ref g-leaf-address) that starts with the name of an output or an
input there, as in `signal(sim, "plant", "pose.q[2]")`. A bare `Symbol` is the
short form of a plain name. At a [primitive](@ref g-primitive)'s path the
outputs are its [ports](@ref g-port). An [assembly](@ref g-assembly)'s own path
addresses its output and input [faces](@ref g-face), which resolve to the
[cells](@ref g-cell) they derive from. The empty path addresses the
[root inputs](@ref g-root-input) and the outputs the root exports, or a
primitive root's own ports. Leave the name out to read a
[bare](@ref g-bare-contract) port, the port `y`, as in
`signal(sim, "integrator")`. The name of an input reads the cell that feeds it,
a root input or the feeding component's port.

`signal` reads what [`gather`](@ref) reads through [`get_output`](@ref), or
through [`get_input`](@ref) where the name is an input's alone. It takes one
address and labels nothing. [`state`](@ref) and [`modes`](@ref) are its siblings
for a component's [stores](@ref g-store).

The value follows whether the model is consistent. Before the first
[`init!`](@ref) the stores hold their declared initial values and the table what
the build's [probe](@ref g-probe) evaluation left. While the model is consistent
it holds a settled [boundary](@ref g-boundary). After a throw it holds what the
throw left, so the read explains a failed `init!` or a failed
[step](@ref g-step).

A path naming no component is refused as `PathResolution`, with the children of
the level it stopped at. Any other miss is refused as `ReadResolution`, a name
the path does not hold, a step the value's type cannot take, or a name left out
where the output [contract](@ref g-contract) is named or at an assembly. The
names in hand include the path's inputs.

A simulation's `signal(sim, path, leaf)` reads its model's, and is refused as
`ServiceLifecycle` while the simulation runs. A published
[snapshot](@ref g-snapshot) serves a running simulation, as in
`signal(latest(sim), path, leaf)`.

# Examples

```jldoctest
julia> import Redstone: Group, Simulation, init!, set, signal, step!

julia> import Redstone.Library: Integrator

julia> tank = Group((; integrator = Integrator(; x0 = 0.0));
                    input_wires = "rate" => "integrator/u",
                    output_wires = "integrator/y" => "level");

julia> sim = Simulation(tank; h_max = 1//4);

julia> init!(sim, set(u = (rate = 2.0,)));

julia> step!(sim; steps = 2);

julia> signal(sim, "integrator")
1.0

julia> signal(sim, "", :level)
1.0
```
"""
signal(model::Model, path::AbstractString, leaf::Union{Symbol,AbstractString} = "") =
    gather(model, ReadSelector(:signal, String(path), _authored_leaf(leaf)))

# Design: §7.3, §11.3, §14.4, Appendix B, D-317, D-440, D-488.
"""
    state(model::Model, path::AbstractString) -> Any
    state(sim::Simulation, path::AbstractString) -> Any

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

The value follows whether the model is consistent. Before the first
[`init!`](@ref) the stores hold their declared initial values and the
[table](@ref g-signal-table) what the build's [probe](@ref g-probe) evaluation
left. While the model is consistent it holds a settled
[boundary](@ref g-boundary). After a throw it holds what the throw left, so the
read explains a failed `init!` or a failed [step](@ref g-step).

A path naming no component is refused as `PathResolution`, with the children of
the level it stopped at.

A simulation's state is its model's, and the read is refused as
`ServiceLifecycle` while the simulation runs.
"""
function state(model::Model{T}, path::AbstractString) where {T}
    ci = _component_index(model, :state, path)
    ci === nothing && return nothing
    model.executor.sstores[ci] === nothing || return model.executor.sstores[ci][]
    decl = declarations(model.deployment.build.structure.components[ci].declared, CONTINUOUS, T)
    x_offset = first(model.executor.act.layout.xblocks[ci]) - 1
    reconstruct(typeof(decl.x), model.executor.xbuf, x_offset)
end

# Design: §7.3, §11.3, §14.4, Appendix B, D-317, D-440, D-488, D-490.
"""
    modes(model::Model, path::AbstractString) -> Any
    modes(sim::Simulation, path::AbstractString) -> Any

Return the modes of the [component](@ref g-component) at `path`, from its `m`
[store](@ref g-store).

The read changes nothing. Within a [step](@ref g-step) only the component's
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
read explains a failed `init!` or a failed step.

A path naming no component is refused as `PathResolution`, with the children of
the level it stopped at.

A simulation's modes are its model's, and the read is refused as
`ServiceLifecycle` while the simulation runs.
"""
function modes(model::Model, path::AbstractString)
    ci = _component_index(model, :modes, path)
    ci === nothing && return nothing
    store = model.executor.mstores[ci]
    store === nothing ? nothing : store[]
end

# Design: §11.2, §11.3, §14.4, §14.9, §14.10, D-406, D-407, D-488.
# The `Taps` method is linearize.jl's, where `Taps` is defined.
"""
    gather(model::Model, selector::ReadSelector) -> Any
    gather(model::Model, read_set::Reads) -> NamedTuple
    gather(model::Model, tap_set::Taps) -> NamedTuple
    gather(sim::Simulation, selector::ReadSelector) -> Any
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
it now. [`signal`](@ref) reads one [signal](@ref g-signal) by such an address,
and [`state`](@ref) and [`modes`](@ref) each return a
[component](@ref g-component)'s whole [store](@ref g-store).
`gather` serves several values in one call, a read set or a tap set already in
hand such as a trim problem's, and reads under a shared prefix, which a mount
states once.

The value follows whether the model is consistent. Before the first
[`init!`](@ref) the stores hold their declared initial values and the
[table](@ref g-signal-table) what the build's [probe](@ref g-probe) evaluation
left. While the model is consistent it holds a settled
[boundary](@ref g-boundary). After a throw it holds what the throw left, so the
read explains a failed `init!` or a failed [step](@ref g-step).

A path naming no component is refused as `PathResolution`, and any other
selector that does not resolve as `ReadResolution`. A lone selector's refusal is
thrown alone, and a read set's are collected into one throw. A tap set's lists
are evaluated in the order `x`, `u`, `y`, and the first list with a refusal
throws its own. [`get_deriv`](@ref) is refused, since a model between steps
holds no derivative of its state. [`trim!`](@ref) and [`linearize`](@ref) read
it. A bare `NamedTuple` of selectors in place of a read set is refused as
`ReadSetMisuse`.

A simulation's `gather` reads its model's, and is refused as
`ServiceLifecycle` while the simulation runs. A published
[snapshot](@ref g-snapshot) takes the same calls and serves a running
simulation, as in `gather(latest(sim), selector)`. A [device](@ref g-device)'s
`gather(handle, snapshot)` runs its binding's reads.
"""
gather(model::Model{T}, selector::ReadSelector) where {T} =
    gather_selector(selector, model.deployment.build, T, :model, model.executor)
gather(model::Model{T}, read_set::Reads) where {T} =
    gather_read_set(read_set, model.deployment.build, T, :model, model.executor)
gather(::Model, @nospecialize(other)) = _not_a_read_set(other)

# Design: D-440.
"""
The index of the primitive at `path`, or `nothing` at an assembly, a path naming
no component thrown as `PathResolution`.
"""
function _component_index(model::Model, call::Symbol, path::AbstractString)
    structure = model.deployment.build.structure
    diags = Diagnostic[]
    resolve_authored("`$call`", "", first(structure.levels).instance, path, structure, diags)
    isempty(diags) || refuse(only(diags))
    _component_index(structure, path)
end

# Design: §13.4, D-441, D-527.
# `f` takes the model, so a caller whose model's type is not inferred passes a
# named function and builds no closure. A service's stretch holds model code
# alone. Stretches never nest, since `_wrap_step` refuses a `StepError`.
"""
Run the stretch `f(model)`, which stands at the time `t_entry`, and rethrow a throw
out of it as a `StepError` after marking `model` not consistent.
"""
@inline function _hosted(f, model::Model, host::Symbol,
                         t_entry::Float64 = _seconds(model.executor.clock.t))
    _clear_dispatch!(model.executor.cursor)   # a failed stretch left its failing stage there
    try
        f(model)
    catch err
        @atomic :release model.consistent = false   # whatever the host (D-527)
        rethrow(_wrap_step(model, t_entry, host, err))
    end
end

# Design: §13.4, D-059, D-577.
# The only `StepError` constructor, and `_hosted` its only caller.
"""The `StepError` that `err` becomes, framed from `model`'s cursor and clock."""
function _wrap_step(model::Model, t_entry::Float64, host::Symbol, err)
    err isa StepError && throw(InternalInvariant(
        "a StepError reached the catch site (§13.4), which is its only constructor — " *
        "something inside the boundary sequence wrapped one"))
    cursor = model.executor.cursor
    StepError(CursorFrame(cursor.comp == 0 ? nothing :
                              model.deployment.build.structure.components[cursor.comp].path,
                          _fn_name(cursor.fn), cursor.phase, cursor.index, cursor.attempt),
              _seconds(model.executor.clock.t), t_entry, host, _species(model, err))
end

# Design: §9.5, §13.4, D-221.
# Only a fail-fast carrier unwraps. A collected one has no single kind.
"""The cause a `StepError` carries for `err`."""
_species(::Model, err) = err
_species(::Model, err::DiagnosticError{<:Diagnostic}) = err.carried

# Design: §13.2, D-248.
function _species(model::Model, err::FieldError)
    cursor = model.executor.cursor
    cursor.comp == 0 && return err
    ci, family = cursor.comp, _fn_name(cursor.fn)
    comp_entry = model.deployment.build.structure.components[ci]
    declared, tier = comp_entry.declared, comp_entry.tier
    stage1_ports = tuple(model.deployment.build.outputs.components[ci].stage1...)
    stage = family === :y_state ? y_state : family === :y_feedthrough ? y_feedthrough :
            family in (:x_deriv, :s_update, :guard, :handler) ? update_of(tier) : return err
    legal_names = bundle_names(stage, declared, tier, stage1_ports)
    withheld, received = withheld_faces(declared), feedthrough_faces(declared)
    # By names, not by the exact type, since the runtime bundle's value types
    # differ from the probe's at a non-nominal activation (§5.2). A withheld
    # face matches the names of the `u` that `y_feedthrough` receives (§8.2).
    err.type <: NamedTuple || return err
    tier_name = tier === CONTINUOUS ? :continuous : :discrete
    bundle_fields = fieldnames(err.type)::Tuple{Vararg{Symbol}}    # (see `_as_type`)
    bundle_fields == legal_names &&
        return BundleFieldError(path = comp_entry.path, family = String(family), tier = tier_name,
                                field = err.field, legal = collect(legal_names),
                                reason = bundle_read_reason(family, tier, withheld, err.field))
    (family === :y_feedthrough && :u in legal_names && err.field in withheld &&
     collect(Symbol, bundle_fields) == received) || return err
    BundleFieldError(path = comp_entry.path, family = String(family), tier = tier_name,
                     field = err.field, legal = received, reason = :no_feedthrough)
end

# Design: §12.6, D-231, D-273, D-274, D-319, D-429, D-452, D-581.
"""
    checkpoint(model::Model{T}) -> ModelState{T}

Return the model's state at the [boundary](@ref g-boundary) its clock rests on.

The state is a [`ModelState`](@ref), whose docstring lists its fields. The
[stores](@ref g-store) are copied by value. `checkpoint(sim)` wraps the same
state in a [`Checkpoint`](@ref), with what belongs to the run.

[`restore!`](@ref) puts it back, and [`overlay!`](@ref) writes a
[condition](@ref g-condition) onto a model at rest.

`checkpoint` is legal while the model is consistent, after [`init!`](@ref),
`overlay!` or a restore, until a throw inside its code. After an
`InterruptException` inside a [step](@ref g-step) the model is not consistent, as
after any other throw there. It is refused as `ServiceLifecycle` on a model that is not
consistent. A run that ended at a [localized](@ref g-localized) event time
[`t*`](@ref g-t) gives the state there. Restored, it opens a new step at that
time, and an adaptive method may then take other steps than a run that went on.
"""
function checkpoint(model::Model{T}) where {T}
    _assert_consistent(model, :checkpoint)
    executor = model.executor
    clock = executor.clock
    ModelState{T}(copy(executor.xbuf), _held_values(executor)..., capture_table(executor.table),
                  copy(executor.events.prior), checkpoint_stepper(model.stepper), clock.t, clock.t₀,
                  model.deployment)
end

# Design: §12.6, §14, D-319, D-526, D-527.
"""Throw `ServiceLifecycle` unless `model` is consistent."""
function _assert_consistent(model::Model, op::Symbol)
    (@atomic :acquire model.consistent) || refuse(ServiceLifecycle(
        op = op, status = :inconsistent, legal = [:consistent]))
    nothing
end

# Design: §12.6, §12.7, D-254.
"""Collect into `diags` each layout or deployment mismatch of `model_state`."""
function _check_checkpoint!(diags::Vector{Diagnostic}, model::Model, model_state::ModelState)
    recorded, target = model_state.deployment, model.deployment
    recorded.build === target.build || _check_layout!(diags, model.executor, target.build, model_state)
    recorded == target || _walk_deployment!(diags, recorded, target)
    nothing
end

# Design: §12.6, D-319, D-457, D-581.
# Only a hand-built state can fail it, since a door checks its origin and a run
# keeps its clock within the limit.
"""
Collect into `diags`, for the door `call`, an origin the clock's integers cannot
count from or a time that no run from it reaches.
"""
function _check_clock!(diags::Vector{Diagnostic}, call::Symbol, model_state::ModelState)
    t, t₀, deployment = _seconds(model_state.t), model_state.t₀, model_state.deployment
    isfinite(t₀) || return push!(diags, _no_origin(call, t₀))
    clock = _clock_at(t₀, deployment)
    _counts_a_span(clock, deployment) || return push!(diags, _no_origin(call, t₀))
    # past the last end `_place!` would open a span that the integers cannot count
    rows, last_position = deployment.schedule.rows, clock.last_position
    last_end = isempty(rows) ? last_position : _last_due(rows, last_position)
    counted = iszero(clock.unit) || t ≤ _instant(clock, last_end)
    isfinite(t) && t ≥ clock.t && counted ||
        push!(diags, _out_of_range(call, :t, t,
            "the state's time must be finite, at or after its origin t₀ = $t₀, and no later than " *
            "the last due instant, or a fixed step's end with nothing due, that the clock's exact " *
            "integers can count from it — got", "§10.5, §12.6"))
end

# Design: §12.6, §12.7, D-581, D-584.
"""
Collect into `diags`, for the door `call`, what the clock of the state of `cp` is refused
for, or else a last drain that is no start of a step before that clock.
"""
function _check_clock!(diags::Vector{Diagnostic}, call::Symbol, cp::Checkpoint)
    (; state, last_drain) = cp
    reported = length(diags)
    _check_clock!(diags, call, state)
    length(diags) > reported || last_drain === nothing ||
        _origin_clock(state.t₀) ≤ last_drain < state.t ||
        push!(diags, _out_of_range(call, :last_drain, last_drain,
            "the checkpoint's last drain must be `nothing`, or a time from the origin " *
            "t₀ = $(state.t₀) to before the state's own, t = $(state.t) — got", "§12.6"))
end

# Design: §12.6, D-318, D-319.
"""
    restore!(model::Model{T}, model_state::ModelState{T};
             hooks::StepHooks = NoHooks()) -> Nothing

Restore a model state into the model, and settle the restored
[boundary](@ref g-boundary) through the hooks.

`restore!` puts back a state that [`checkpoint`](@ref) took. It copies the state
back, settles the restored boundary through `settled!(hooks)`, and writes the
model consistent last. No [boundary zero](@ref g-boundary-zero) runs. No
event [prior](@ref g-prior) resets either. The call accepts a model that is not
consistent, so a fresh model of the same deployment can take a state another
model produced.

A state whose [fingerprint](@ref g-fingerprint) or deployment does not match
this model is refused as `CheckpointMismatch`. One built by hand, with an origin
the clock's integers cannot carry or a time that no run from it reaches, is
refused as `ArgumentInvalid`. All the
mismatches come in one throw before any write. A state taken at another scalar
type is refused as `CheckpointMismatch` too. A model claimed by a
[`Simulation`](@ref) is refused as `ArgumentInvalid`.

A throw inside the copy or the settling leaves the model not consistent and
arrives as a `StepError` with host `:restore`, an `InterruptException` included.

# Keywords

- `hooks`: the [`StepHooks`](@ref) the restored boundary settles through,
  [`NoHooks`](@ref) for a model stepped on its own.
"""
function restore!(model::Model{T}, model_state::ModelState{T};
                  hooks::StepHooks = NoHooks()) where {T}
    _claimed_gate(model, hooks, :restore!)
    diags = Diagnostic[]
    _check_checkpoint!(diags, model, model_state)
    _check_clock!(diags, :restore!, model_state)
    refuse_any(diags)
    _restore_state!(model, model_state; hooks)
end

# Design: D-319.
restore!(::Model{T}, ::ModelState{S}; kw...) where {T,S} =
    refuse(CheckpointMismatch(what = :scalar, expected = S, found = T))

# Design: D-318, D-319, D-452, D-527, D-534, D-581.
# Ungated, and it trusts the state's clock, so a caller runs the door's checks
# first. The stepper's state goes back with no discontinuity notice, so the next
# step proposes what the original's did.
function _restore_state!(model::Model, model_state::ModelState; hooks::StepHooks = NoHooks())
    @atomic :release model.consistent = false   # the door's first write (D-527)
    # a restore runs no component
    _hosted(model, :restore, _seconds(model_state.t)) do model
        _phase!(model.executor.cursor, :restore)
        _restore_state!(model.executor, model_state)
        _place!(model)
        _reset_steps!(model)
        restore_stepper!(model.stepper, model_state.stepper)
        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)
    end
    @atomic :release model.consistent = true
    nothing
end
