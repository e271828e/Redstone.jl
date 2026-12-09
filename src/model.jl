# The model layer (§9.2, §12.6, D-317): a deployment materialized at one
# scalar, and everything done to it with no simulation around it — the frame's
# hooks, the doors, evaluation, the boundaries, the stepper seam's framework
# side, the reads, the one `StepError` constructor and the checkpoint's
# model-level half, with its two doors `checkpoint(model)` and `restore!(model,
# model_state)`. Every write of a model's status lives here, the doors' and the
# one host's, `_hosted`, which the frame (frame.jl) and the services' evaluations
# (trim.jl, linearize.jl) call as well.

# Design: §9.1, §9.2, §9.4, §9.5, §9.7, §11.8, §12.1, §12.6, §14.3, Appendix C,
# D-254, D-256, D-317, D-318, D-320.
# Deploying and materializing are two steps (D-254). The scalar picks the
# activation the entries compile over, through `activation(deployment.build,
# T)`, which serves the nominal `Float64` entry the build inserted and derives
# and caches any other (§9.4). Any other `T` is refused before an activation is
# read (§9.2, §9.5, D-320). `chunk_size` is the unroll width `compile` takes,
# refused with reason `:range` (Appendix C). The two other forms are defined as
# the compositions. The deployment is held once, and through it the build, the
# schema authority a condition resolves against (§9.1, §14.3): a second
# reference would be an invariant with no enforcer (§12.1, D-256). Every buffer
# set has exactly one owner, so a service invocation instantiates an executor
# of its own from the same cached layouts rather than writing through this one
# (§9.2, §9.7). Only the model's own doors and catch sites write `status`, and
# `lifecycle(sim)` reads it (§12.6, D-317). `claimed` is set by
# `Simulation(model)` through a compare-and-swap (§9.2, §12.6, D-318). A
# simulation's drain folds `frame_diag` into the loop's account at each frame
# top, beside the loop's own cell (§11.8, D-317). The claim's gate refuses the
# internal `apply!` on a claimed model as well.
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

A model holds seven values, each a field.

- `deployment`: the deployment it materializes, and through it the build.
- `exec`: the executor this model owns, with its stepper and its buffers.
- `status`: the model's lifecycle state, `:built`, `:consistent` or
  `:inconsistent`.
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

`status` is `:built` until [boundary zero](@ref g-boundary-zero) completes, and
`:consistent` once it has completed or a state has been restored. A throw inside
a door returns it to `:built`, whether in `init!`'s boundary zero, `overlay!`'s
settling or a restore. A throw inside a frame writes `:inconsistent`, an
`InterruptException` included. Only the model's own calls write it.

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
mutable struct Model{T,E}
    const deployment::Deployment
    const exec::E
    @atomic status::Symbol
    @atomic claimed::Bool
    const frame_diag::DiagCell
    fresh::Bool   # the next stage's table is the last boundary's (§10.3, D-447)
    floor_reported::Bool   # the frame's `StepFloor` report is filed (§10.2, D-460)
end

# The scalars `Float64` embeds exactly into (D-320): itself, and a concrete `Dual`
# over one of them, at any depth.
_embeds_float64(::Type{Float64}) = true  # COV_EXCL_LINE
_embeds_float64(::Type{ForwardDiff.Dual{Tag,V,N}}) where {Tag,V,N} = _embeds_float64(V)
_embeds_float64(::Type) = false  # COV_EXCL_LINE

function Model(deployment::Deployment, ::Type{T} = Float64; chunk_size = 16) where {T}
    _embeds_float64(T) || throw(DiagnosticError(
        ArgumentInvalid(call = :Model, reason = :scalar, argument = :T, value = T)))
    # The call's keyword is not a deployment parameter, so it is an
    # `ArgumentInvalid`, collected as the call's one throw (Appendix C, D-256).
    diags = Diagnostic[]
    chunk_size isa Integer && chunk_size ≥ 1 ||
        push!(diags, ArgumentInvalid(call = :Model, reason = :range,
                                     argument = :chunk_size, value = chunk_size))
    isempty(diags) || throw(DiagnosticError(diags))
    act = activation(deployment.build, T)
    exec = compile(deployment.build, act, deployment.schedule; chunk_size = Int(chunk_size),
                   algorithm = deployment.algorithm)
    _set_origin!(exec.clock, 0//1, deployment.lattice.unit)   # a zero origin until `init!` (D-457)
    Model{T,typeof(exec)}(deployment, exec, :built, false, DiagCell(EMPTY_DIAG), false, false)
end

# The two sugar forms, each *defined as* the composition (§9.2, D-254). The
# materialization's keyword is named, and every other keyword is the
# deployment's, passed through so the keyword list has one home.
Model(build::Build, ::Type{T} = Float64; chunk_size = 16, kw...) where {T} =
    Model(Deployment(build; kw...), T; chunk_size)
Model(root::AbstractComponent, ::Type{T} = Float64; kw...) where {T} =
    Model(build(root), T; kw...)

# --- the seeded-half scratch world (§14.8, D-213) ------------------------------
# Shared by the two stopped-sim services, trim.jl and linearize.jl, which run
# the same two-half scratch world, with and without a commit, and by `init!` at
# a non-nominal scalar, which runs its nominal half alone (D-481).

# One scratch model: the same buffer set the model owns, at whatever scalar,
# from the same cached activation and the same deployment — and it dies with
# the call (§9.2, §14.8, glossary `scratch`, D-317).
_scratch(model::Model, ::Type{T}) where {T} =
    Model(model.deployment, T; chunk_size = model.exec.chunk_size)

# D-213's copy: a frozen component's stages are outside the seeded activation's
# executable set (§9.4), so its output cells can only come from the nominal half
# — where the authored `s` has just been published by the establishment round.
# A discrete producer's cells are pinned `Float64` at every activation, so this
# is a value copy; the zero-partial embedding happens where a continuous
# consumer reads them (§14.3).
function _establish_frozen!(seeded_exec::Executor, act::Activation{T},
                            nominal_exec::Executor, build::Build) where {T}
    for (ci, entry) in enumerate(build.structure.components)
        _frozen(entry.tier, T) || continue
        path = entry.path
        for name in _ports(build.outputs.components[ci])
            scatter_cell!(seeded_exec.store, act.layout.addr[(path, name)],
                     gather_cell(nominal_exec.store, nominal_exec.act.layout.addr[(path, name)]))
        end
    end
    nothing
end

# `init!`'s nominal half at a non-nominal scalar (§9.4, D-213, D-481): a
# `Float64` scratch takes the model's authored state, `x` and the root inputs
# with their partials dropped, `s` and `m` as they are, since a store's type is
# the same at every activation, and the clock. It then runs what the model runs
# at boundary zero, projection and one establishment round, with no events and
# no `s_update`, and the frozen cells are copied back. A model with no frozen
# component builds no scratch. The projection and the round are a stretch hosted
# on the scratch, which `init!` runs before its own, so a throw there is
# boundary zero's `StepError` from the scratch's cursor, the model already
# `:built` (§13.4).
function _establish_frozen!(model::Model{T}, origin::Rational{Int}) where {T}
    build = model.deployment.build
    any(entry -> _frozen(entry.tier, T), build.structure.components) || return nothing
    exec = model.exec
    nominal = _scratch(model, Float64)
    nominal_exec = nominal.exec
    nominal_exec.xbuf .= _drop_partials.(exec.xbuf)
    for ci in eachindex(exec.sstores)
        exec.sstores[ci] === nothing || (nominal_exec.sstores[ci][] = exec.sstores[ci][])
        exec.mstores[ci] === nothing || (nominal_exec.mstores[ci][] = exec.mstores[ci][])
    end
    for face in build.structure.root_inputs
        addr = nominal_exec.act.layout.addr[("", face)]
        value = gather_cell(exec.store, exec.act.layout.addr[("", face)])
        scatter_cell!(nominal_exec.store, addr, _drop_partials(_port_type(addr), value))
    end
    _set_origin!(nominal_exec.clock, origin, model.deployment.lattice.unit)
    _hosted(nominal, 0, :boundary_zero) do nominal
        # the phases boundary zero's own projection and round stand at (§13.4)
        _phase!(nominal.exec.cursor, :project)
        _projects!(nominal.exec.events, nominal.exec.xbuf, nominal.exec.cursor)
        _establishment_round!(nominal)
    end
    _establish_frozen!(exec, exec.act, nominal_exec, build)
end

# A value at the nominal cell type `P`, each `Dual` leaf taken at its value at
# every depth and every other leaf as it is.
_drop_partials(::Type{P}, value) where {P} =
    reconstruct(P, Any[_drop_partials(leaf) for leaf in _leaf_values(value)], 0)
_drop_partials(leaf::ForwardDiff.Dual) = _drop_partials(ForwardDiff.value(leaf))
_drop_partials(leaf) = leaf

# Design: §10.2, §10.3, §10.4, §11.2, D-317, D-445, D-447, D-452.
# A subtype is a struct with concrete fields, built once per advance. §11.2's
# rule that every boundary publishes before integration resumes is a contract
# on `settled!`. The top hook returns whether it wrote a value into the model,
# which raises the stepper's discontinuity notice and tells the frame its first
# step cannot reuse the table. Whether the frame continues the last one with
# nothing written in between is the caller's to say, to `run_frame!` (frame.jl),
# so the hook reports its own write and nothing else. The fresh table after a
# boundary inside a frame rests on `settled!` writing nothing into the model, a
# contract the code does not enforce. The simulation's hooks are `LoopHooks`
# (sim.jl).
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

# The claim's gate at the top of each model door (D-318): a claimed model
# refuses every hooks but its simulation's. The `LoopHooks` method (sim.jl)
# returns `nothing`, so dispatch compiles the check away on the loop's path.
# The gated doors are `init!`, `overlay!`, `apply!` and `restore!` here,
# `frame!` in frame.jl and `trim!` in trim.jl. The stepping primitives
# `evaluate!`, `integrate!`, `boundary!`, `offtick_boundary!` and
# `boundary_zero!` stay ungated.
_claimed_gate(model::Model, ::FrameHooks, call::Symbol) =
    (@atomic :acquire model.claimed) && throw(DiagnosticError(ArgumentInvalid(
        call = call, reason = :claimed, argument = :model)))

# Design: §9.4, §13.4, §14.3, §14.5, §14.6, D-223, D-317, D-481.
# The model's door into `:consistent`. The plan method, `init!(model,
# plan::ConditionPlan; t0, hooks)`, does the writes alone, so the simulation's
# `init!` can resolve before it touches its run. Boundary zero is a stretch
# hosted on the model (§13.4, D-223), where a throw takes the one `StepError`
# constructor with the frame from the cursor. At a non-nominal scalar the
# nominal projection and round that establish the frozen cells run first, as a
# stretch hosted on their scratch under the same host (D-481). Nothing reads the
# return of `settled!(hooks)` here. An interrupt has no stop path in a service,
# so the host wraps it like any throw (D-441).
"""
    init!(model::Model, condition = set(); t0 = 0,
          hooks::FrameHooks = NoHooks()) -> Nothing

Initialize the model from a [condition](@ref g-condition) on the declared
defaults, and run [boundary zero](@ref g-boundary-zero) at `t0`.

`init!` resets the state to the declared defaults, applies the condition's
overrides and sets the clock to `t0`. It sets every event [prior](@ref g-prior)
to not [holding](@ref g-edge-semantics). It then runs boundary zero, which
settles through `settled!(hooks)`, and the model's status becomes `:consistent`.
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
and host `:boundary_zero`, an `InterruptException` included. It writes the
status back to `:built`. A throw from `settled!(hooks)` propagates as it is, the
status left `:built`.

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
    @atomic :release model.status = :built   # the door's first write (D-441)
    establish_defaults!(exec.xbuf, exec.sstores, exec.mstores,
                        model.deployment.build.structure.components,
                        activation(model.deployment.build, T).decls)   # D-063's reset
    _apply_plan!(model, plan)
    # the origin exact, and the clock the float nearest it in the model's scalar (D-260, D-457, D-458)
    _set_origin!(exec.clock, origin, model.deployment.lattice.unit)
    fill!(exec.events.prior, false)   # every prior not-holding (§10.6)
    # the stepper's carried state as bound, so the run is a function of the condition (D-452)
    reset_stepper!(exec.stepper)
    _establish_frozen!(model, origin)   # a non-nominal scalar's frozen cells, hosted on its scratch (D-481)
    _hosted(boundary_zero!, model, 0, :boundary_zero)
    settled!(hooks)                   # the boundary-zero snapshot (§11.2, §14.5)
    @atomic :release model.status = :consistent   # boundary zero completed (D-317)
    nothing
end

# The origin `init!` and `trim!` take, before any write or search: held exact
# (D-457), and with a first frame the run may take, inside the lattices' `Int`
# range and resolved by the origin's clocks (D-450). Returns the exact origin.
function _check_origin(model::Model, call::Symbol, t0)
    origin = _origin(call, t0, model.deployment)
    _last_frame(model.deployment, _origin_clock(origin)) ≥ 1 ||
        throw(DiagnosticError(ArgumentInvalid(call = call, reason = :range, argument = :t0,
                                              value = t0)))
    origin
end

# The origin a door takes, exact (D-457): an integer, a rational or a finite
# float at its exact value. Anything else, an irrational among them, one that
# `Rational{Int}` cannot hold exactly, and one whose run the clock's integers
# cannot carry, is refused as `ArgumentInvalid` `:range` on `t0`. `Rational{Int}`
# rationalizes a float whose exact value needs a denominator past `Int`, such as
# `1e-4`, so the result is compared with the float, exactly, and refused unless
# equal.
_exact_origin(t0::Union{Integer,Rational{<:Integer}}) = Rational{Int}(t0)
function _exact_origin(t0::AbstractFloat)
    isfinite(t0) || return nothing
    origin = Rational{Int}(t0)
    origin == t0 ? origin : nothing
end
_exact_origin(t0) = nothing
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

# The grid integers of an origin on a deployment's lattice, checked against the
# run the origin may take (D-457). The loop's clock arithmetic is unchecked, so
# the checked formula runs here at the run's two ends: the origin, and one frame
# past the last frame `_last_frame` allows, each at the lattice's largest step
# count per span, a span of the whole frame. Every count the loop forms lies
# between the two ends' counts and every step count at most theirs, so each
# product's magnitude stays within the ends'. The sum lies between the origin's
# product and the far end's sum, or the far end's product for a negative
# origin, each checked here. Throws `OverflowError` where the integers cannot
# carry the run.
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

# Design: §12.6, §14.1, §14.3, D-429.
# The state what-if on a model at rest, settled by the boundary routine over the
# empty due set (D-445): projection and the event phase, every discrete entry
# gated out and no update run, so an overlaid store is the next tick's state and
# its held cell stays (D-273). The priors are the doors' business: `init!`
# resets them, `overlay!` keeps them, so only a guard the overlay moved into
# holding fires here. The plan method,
# `overlay!(model, plan::ConditionPlan; hooks)`, writes alone, so the
# simulation's `overlay!` can resolve before it touches its run. A plan carries
# the merge base it was resolved with: one resolved with the default `bases`
# merges a partial store entry onto the declared default.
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
[boundary](@ref g-boundary) goes through `settled!(hooks)`, and the status
returns to `:consistent`.

`overlay!` needs what [`checkpoint`](@ref) needs, the model `:consistent` and
its clock on a [frame top](@ref g-frame). Otherwise it is refused as
`ServiceLifecycle` or `CheckpointMidFrame`. The condition resolves against the
build with [`init!`](@ref)'s diagnostics, so one that does not resolve is
refused as `ConditionResolution`, `PathResolution`, `DuplicateConditionLeaf` or
`ConditionNodeMisuse`. A model claimed by a [`Simulation`](@ref) is refused as
`ArgumentInvalid`.

A second method takes the condition already resolved, and serves the
simulation's own `overlay!`.

A throw inside the settling, an `InterruptException` included, arrives as a
`StepError` with host `:overlay` and the frame the clock sits at. It writes the
status back to `:built`, with the stores partly written as a failed
[boundary zero](@ref g-boundary-zero) leaves them. A throw from
`settled!(hooks)` propagates as it is, the status left `:built`.

# Keywords

- `hooks`: the [`FrameHooks`](@ref) the settled boundary goes through,
  [`NoHooks`](@ref) for a model stepped on its own.
"""
function overlay!(model::Model{T}, condition = set(); kw...) where {T}
    _claimed_gate(model, get(kw, :hooks, NoHooks()), :overlay!)
    _assert_at_rest(model, :overlay!)   # the stores are the merge base, so the gate precedes the resolve
    plan = resolve_condition(condition, model.deployment.build, T;
                             bases = _store_values(model.exec))
    overlay!(model, plan; kw...)
end

function overlay!(model::Model, plan::ConditionPlan; hooks::FrameHooks = NoHooks())
    _claimed_gate(model, hooks, :overlay!)
    k = _assert_at_rest(model, :overlay!)
    @atomic :release model.status = :built   # the door's first write (D-441)
    _apply_plan!(model, plan)
    discontinuity!(model.exec.stepper)       # the overlaid state is a discontinuity (D-452)
    _hosted(offtick_boundary!, model, k, :overlay)   # the settling: the empty due set
    settled!(hooks)                   # the overlay boundary's snapshot (§11.2, §12.6)
    @atomic :release model.status = :consistent
    nothing
end

# The merge bases read off a model at rest (§14.1, D-429): the stores as they
# stand, in `_store_bases`' order, `nothing` where a component has none.
_store_values(exec::Executor) =
    [(store, ci, st === nothing ? nothing : st[])
     for ci in eachindex(exec.sstores) for (store, st) in ((:s, exec.sstores[ci]), (:m, exec.mstores[ci]))]

# The public door gates; the simulation's forwarding method and `init!` take
# the inner one (D-318).
apply!(model::Model, plan::ConditionPlan) =
    (_claimed_gate(model, NoHooks(), :apply!); _apply_plan!(model, plan))
_apply_plan!(model::Model, plan::ConditionPlan) = apply!(model.exec, plan)

# Design: §9.8.
# These are the bodies the loop runs, not re-derivations, which is what makes
# the §9.8 measurement honest. The empty `ticks` compiles to a no-op whose
# allocation check passes vacuously.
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
# Each instant is written from its own index on its own lattice, never
# accumulated; the frame loop (frame.jl), the checkpoint and the loop all read
# them from here. Positions are compared as whole units of the deployment's
# `Lattice`, so a coincidence is an integer equality and never a float one.

"""Frame top `k`, the `Float64` nearest `t₀ + k·Δt_frame`, computed from the
index and never accumulated (§10.4, D-456). The clock write below converts it
into the deployment's scalar (D-260)."""
_grid_time(model::Model, k::Int) = _instant(model.exec.clock, k * model.deployment.lattice.frame)

# A due instant off the frame tops, the float nearest `t₀ + n·Δt_base`, from its
# base-tick index (§10.4, D-445, D-456). An interior step end is frame.jl's,
# from its span's start and its count in the span (D-449).
_tick_time(model::Model, n::Int) = _instant(model.exec.clock, n * model.deployment.lattice.base)

# The next due instant strictly past `position` (in units from `t₀`): the first
# base-tick index there that some row's gate admits, one modular computation
# per row (§10.5, D-445), and that index's position. No row, no due instant:
# the position is `typemax(Int)`, past every frame. `Lattice`'s `max_frame`
# keeps both inside `Int`.
function _next_due(rows::Vector{ScheduleEntry}, base::Int, position::Int)
    isempty(rows) && return (0, typemax(Int))
    first_tick = fld(position, base) + 1
    tick = typemax(Int)
    for row in rows
        tick = min(tick, first_tick + mod(row.Φ - first_tick, row.D))
    end
    (tick, tick * base)
end

# Whole frames from the origin `t₀` until the frame top `t₀ + k·Δt_frame` first
# reaches the bound `t` (§12.4, §12.6), and its floor sibling, the last frame
# top at or before `t`. Both carry a slack of a few ulps in frame units, at the
# larger of `|t|` and `|t₀|`, since `t₀ + k·Δt_frame` and `t - t₀` both round
# at that magnitude. `0.3/0.1` is `2.9999999999999996`. A clock is the float
# nearest its instant (D-456), so from the exact origin `-3//10` frame 3 reads
# `0.0`, while from the float `-0.3` it reads about `1.1e-17`, whose own ulps
# absorb none of that. `t` and `t₀` are any reals, an exact origin read at the
# site as boundary zero's clock (store.jl's `_origin_clock`, D-458), and the
# stride is `Float64` (D-260, D-457). A bound at or
# before the origin is frame 0, whatever its distance, so `_frames_to` never
# rounds a count `Int` cannot hold on that side. `_frames_fit` is the doors'
# check for the other side, `_frames_to`'s mirror before its conversion: the
# frame the bound lands on is at most the last frame the run may take (§10.5,
# D-450), and `Inf` maps onto the unbounded budget.
_frame_slack(t::Real, t₀::Real, Δt_frame::Float64) = 4 * eps(max(abs(t), abs(t₀))) / Δt_frame
_frames_fit(t::Real, t₀::Real, Δt_frame::Float64, last_frame::Int) =
    isinf(t) || (t - t₀) / Δt_frame - _frame_slack(t, t₀, Δt_frame) ≤ last_frame
function _frames_to(t::Real, t₀::Real, Δt_frame::Float64)
    isinf(t) && return typemax(Int)
    count = (t - t₀) / Δt_frame - _frame_slack(t, t₀, Δt_frame)
    count ≤ 0 ? 0 : ceil(Int, count)
end
_frame_at(t::Real, t₀::Real, Δt_frame::Float64) =
    floor(Int, (t - t₀) / Δt_frame + _frame_slack(t, t₀, Δt_frame))

# The last frame a run from the origin `t₀` may take (§10.5, D-445, D-450): the
# lesser of the lattices' `max_frame` and the last frame whose clocks the origin
# resolves. Every clock the loop writes in frame `k` is the float nearest its
# instant (`_instant`, D-458), and rounding to nearest keeps order, so two boundaries
# never swap. Two a gap `δ` apart take distinct clocks while an ulp of their
# instant `t` stays below `δ`, which holds while `|t| < 2^52·δ`, and
# `|t| ≤ |t₀| + 2·(t - t₀)`, `t = t₀ + k·Δt_frame` the frame's end. `reach` is
# `2^50·δ`, a factor 4 inside that, left as the margin for the float arithmetic
# that computes the last frame. The frame count it leaves is a few flops per
# call, so nothing is stored where `t₀` is set.
function _last_frame(deployment::Deployment, t₀::Float64)
    lattice = deployment.lattice
    room = (lattice.reach - abs(t₀)) / (2 * Float64(deployment.Δt_frame))   # k < room
    min(lattice.max_frame, room ≤ 1 ? 0 : ceil(Int, room) - 1)
end
_last_frame(model::Model) = _last_frame(model.deployment, _origin_clock(model.exec.clock.t₀))

# The same three over a deployment's lattices from an origin, and over a model's
# own clock, so no caller rebuilds the triple (§12.6, D-445).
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

"""
One RHS evaluation: *evaluating the RHS means running the sweep* (§5.3). The
interior variant of each sweep block, then the `x_deriv` block
against the complete fresh table. Leaves `ẋbuf` holding the derivative of
whatever `xbuf` holds.
"""
@inline function evaluate!(exec::Executor)
    exec.cursor.index += 1          # §13.4: the stage ordinal counts RHS evaluations,
    exec.bodies.sweep_1()           # so the backends stay untouched
    exec.bodies.sweep_2()
    exec.bodies.rhs()
    nothing
end

# A step's first stage over a fresh table runs the `x_deriv` block alone (§10.3,
# D-447): the table is the last boundary's, at the state, time, modes and inputs
# the stage reads, so the sweep would recompute it unchanged. The frame loop arms
# the flag through `integrate_step!`, and the first evaluation disarms it, so
# every other caller sweeps.
@inline function evaluate!(model::Model)
    model.fresh || return evaluate!(model.exec)
    model.fresh = false
    model.exec.cursor.index += 1
    model.exec.bodies.rhs()
    nothing
end

# Design: §5.3, §10.6, §14.5, D-205, D-429, D-445.
# The one boundary routine, over its due set (§6.3, §10.5, D-185): a tick
# index at a due instant, `nothing` at a boundary where nothing is due, and `ESTABLISH` at
# boundary zero, whose sweep admits every discrete output stage and whose
# updates keep the ordinary gate at index 0 (D-205). The empty due set is arity
# selection, never a sentinel index failing every gate. Projection comes first,
# between integration's write and its decode, then the event phase with the due
# set fixed for the whole boundary, then the due updates after quiescence,
# reading post-transition values off the settled table, so a discrete
# component's cells carry `y[k]` from `s[k]` while `s_update` produces `s[k+1]`.
# The event phase reports a `FiringBudget` into the model's `frame_diag` (§11.8,
# D-317). A boundary where a handler fired or a tick ran raises the stepper's
# discontinuity notice as it settles, boundary zero's included, so a checkpoint
# taken there holds what the backend did with it (§10.2, D-452).
@inline function run_boundary!(model::Model, due)
    _phase!(model.exec.cursor, :project)
    _projects!(model.exec.events, model.exec.xbuf, model.exec.cursor)
    fired = event_phase!(model, due)
    run_ticks!(model, due)
    (fired || due !== nothing) && discontinuity!(model.exec.stepper)
    nothing
end

@inline run_ticks!(::Model, ::Nothing) = nothing
@inline run_ticks!(model::Model, tick::Int) =
    (_phase!(model.exec.cursor, :ticks); model.exec.bodies.ticks(tick); nothing)
@inline run_ticks!(model::Model, ::Establish) =
    (_phase!(model.exec.cursor, :ticks); model.exec.bodies.ticks(0); nothing)

"""
The boundary macro-sequence at a due instant, `tick` its base-tick index
(§5.3, §10.6):

> integrate → project → [sweep → guards → handlers] iterated to quiescence
> (under the firing budget) → all due `s_update` calls
"""
@inline boundary!(model::Model, tick::Int) = run_boundary!(model, tick)

"""
The macro-sequence at a boundary where nothing is due: projection and the event
phase in full, with the empty due set by arity selection (§10.5, D-185), so
consistency is restored and nothing discrete can move.
"""
@inline offtick_boundary!(model::Model) = run_boundary!(model, nothing)

"""
Boundary zero's macro-sequence (§14.5, D-205): the ordinary one, with the
sweep's discrete entries admitted **due or not**. Every output stage runs and
publishes — from the authored `s` and the `t₀` table, in the ordinary sorted
walk — so the `t₀` snapshot carries the authored world fully evaluated and no
published cell holds the probe's synthesized values (§14.6's barrier extended
from the root inputs to the whole table).

The `s_update` calls keep the ordinary gate at index 0, which under the
canonical residue admits exactly `Φ₀ = 0` (§6.3): that evaluation is
establishment, not a scheduled sample, and an offset component's first
*consumed* sample stays its `Φ₀·Δt_base` tick's. A component frozen at a
non-nominal activation has no entries here at all (§9.4's executable set), so
its pinned cells keep what `init!`'s nominal half established just before
(D-481).

Never called bare: the model's `init!` (above) hosts it, the one door
that runs it (D-274), wrapping a throw as §13.4's catch does (D-223, D-317).
"""
@inline boundary_zero!(model::Model) = run_boundary!(model, ESTABLISH)

# One iteration round's sweep: the whole gated schedule (§10.6), in the due-set
# arity the boundary fixed — never the update laws, which wait for quiescence.
@inline _round!(exec::Executor, tick::Int) =
    (exec.bodies.sweep_1(tick); exec.bodies.sweep_2(tick); nothing)
@inline _round!(exec::Executor, ::Nothing) =
    (exec.bodies.sweep_1(); exec.bodies.sweep_2(); nothing)
# Boundary zero's round: the whole schedule, gated by nothing (§14.5, D-205).
@inline _round!(exec::Executor, tick::Establish) =
    (exec.bodies.sweep_1(tick); exec.bodies.sweep_2(tick); nothing)
@inline _round!(model::Model, tick) = _round!(model.exec, tick)

# The establishment round outside boundary zero (§14.5, §14.8, D-205, D-213,
# D-481): every discrete output stage, due or not, standing where boundary
# zero's first round stands. The nominal halves of `init!`, `trim!` and
# `linearize`'s `about` form run it, each inside its own stretch.
@inline _establishment_round!(model::Model) =
    (_phase!(model.exec.cursor, :round, 1); _round!(model, ESTABLISH); nothing)

"""
The event phase (§10.6): [sweep → guards → handlers] iterated to quiescence,
the fixed point where a round of handlers fires nothing. The first round always
runs — it is the boundary sweep that restores table consistency — so a model
with no events degenerates to exactly that sweep, with no register work at all.

An event fires in a round iff its predicate is observed holding, the sample
observed before it was not-holding, and its firing count for this boundary is
below the budget; at most one event fires per component per round, the first
eligible in declaration order — priority with re-decision. The one register
subtlety is D-191's: an eligible-but-blocked event's last-observed sample is
*not* overwritten, so the edge it presented stands into the next round. Budget
exhaustion degrades rather than throwing: the event's further edges at this
boundary are lost under a `FiringBudget` warning, at most once per event per
boundary, while every other event iterates untouched. At quiescence the prior
is updated unconditionally from the final samples — every prior an honest
observation of a settled boundary. Returns whether any handler fired, which the
boundary's discontinuity notice reads (D-452).
"""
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
        _guards!(events, model.exec.store, model.exec.xbuf, model.exec.cursor)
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
            # A blocked edge stays unconsumed (D-191): only the eligible-but-
            # blocked sample stands; every other event takes this round's.
            (eligible && !firing) || (events.last[i] = events.now[i])
        end
        any_fired || break
        fired = true
        _fire!(events, model.exec.store, model.exec.xbuf, model.exec.cursor)
        cursor.index += 1
        _round!(model, tick)
    end
    copyto!(events.prior, events.last)
    fired
end

# --- the stepper seam, framework side (§10.2, D-452) ----------------------------

"""
    integrate!(model, h)
    integrate!(sim, h)

One step of the continuous state from `t`, offered the length `h`, delegated
across the stepper seam to whichever backend the deployment bound (stepper.jl).
The step runs the Model's attempt loop toward `t + h`: a backend that proposes
nothing takes `h` whole, and a retry after a rejection never passes `t + h`.
The seam is never entered empty: with no continuous state the step degenerates
to advancing `t`, the backend is simply not called, and no backend contract has
to say what it would do at N = 0.
"""
@inline integrate!(model::Model, h) =
    (integrate_step!(model, h, model.exec.clock.t + h, nothing, false); nothing)

# Design: §10.2, §10.3, §13.4, D-157, D-447, D-452, D-460.
# The Model's step over the seam: attempts from the clock until the backend
# accepts one, and the accepted length returned. `h` is the first attempt's
# length; after a rejection the backend's proposal, shaped toward `t_limit`, the
# instant no attempt may pass, is the next one's. `k` is the frame the step lies
# in, which a nonfinite state's report names, and `fresh` says the table is the
# last boundary's, which the first attempt's first `evaluate!` reads without a
# sweep. A rejected attempt leaves its stages in the table, so the next one
# sweeps. An accepted trial is checked before the commit (D-157), and a rejected
# one is discarded unread: the state buffer takes the step's start back from
# `startpoint`, the clock its value. The flag is disarmed after each attempt, so
# it never outlives the step. The floor bounds the attempts (D-460): an attempt
# the shaping rule can shorten no further is accepted whatever the backend's
# verdict, and the attempt after the budget's last is the floor's, so a step
# makes at most `attempt_budget + 1` attempts. A fixed-step backend always
# accepts and never reaches either.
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
        accepted = attempt!(exec.stepper, model, h)
        model.fresh = false
        # no shorter step is allowed, so the floor's attempt is taken (D-460)
        accepted || (_at_floor(model, h, t, t_limit) &&
                     (accepted = _report_floor!(model, t, h, attempt, :rejected)))
        if accepted
            clock.t = t + h
            _check_finite!(model, exec.xnext, k)
            copyto!(exec.xbuf, exec.xnext)
            return h
        end
        copyto!(exec.xbuf, first(startpoint(exec.stepper)))
        clock.t = t
        fresh = false
        if attempt == model.deployment.attempt_budget
            h = _shaped(model, Float64(model.deployment.h_min), t, t_limit)
            _report_floor!(model, t, h, attempt, :budget)
        else
            h = _shaped(model, propose(exec.stepper), t, t_limit)
        end
    end
end

# A proposal shaped into the length of a step from `t` (§10.2, §10.5, D-460):
# clamped into `[h_min, h_max]`, then the distance `r` to `t_limit`, the instant
# no step may pass, taken in `N = ⌈r / cap⌉` equal steps, `N` capped at
# `⌊r / h_min⌋` and at least 1. Division never cuts a step below the floor, and
# a distance shorter than the floor is one step. A single step is the remainder
# itself, so it ends on the instant. Both roundings carry a slack of a few ulps
# of the clock, as `_frame_slack` does, so a constant proposal that divides the
# distance takes its count and no step more; the counts stay floats, so no
# distance overflows them. A proposal that is not a number is the backend's
# bug and is refused here, since the clamp would otherwise read it as the whole
# remainder. No shaped length fails to advance the clock: the clamp lifts every
# proposal to `h_min`, and the doors refuse a run whose clock cannot resolve it.
@inline function _shaped(model::Model, proposal::Float64, t, t_limit)
    remaining = t_limit - t
    steps = _shaped_steps(model, proposal, t, t_limit)
    h = steps == 1 ? remaining : remaining / steps
    isnan(proposal) && _refuse_nan_proposal(model, proposal, t)   # the throw is the cold path
    h
end

# The step count `_shaped` divides by, and the floor's, the largest count the
# cap allows: the shortest step the rule can give from `t`. `NaN` passes
# through, for `_shaped`'s refusal.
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

# Whether an attempt of length `h` toward `t_limit` is the floor's: no proposal
# shapes a shorter one from `t` (D-460).
@inline _at_floor(model::Model, h, t, t_limit) =
    _seconds(h) ≤ _seconds((t_limit - t) / _floor_steps(model, t, t_limit))

# The floor's warning, at most one report a frame, into the model's own cell
# (§11.8, D-460). Returns `true`, the acceptance it reports.
@noinline function _report_floor!(model::Model, t, h, attempts::Int, reason::Symbol)
    model.floor_reported && return true
    model.floor_reported = true
    report_cell!(model.frame_diag, StepFloor(_seconds(t), _seconds(h),
                                             Float64(model.deployment.h_min), attempts, reason))
    true
end

# The refusal is the framework's own act at the start of an attempt, between
# dispatches, so the cursor names integration and no component (§13.4, D-502).
@noinline function _refuse_nan_proposal(model::Model, proposal, t)
    _phase!(model.exec.cursor, :integrate)
    throw(InternalInvariant(
        "the backend proposed a step of $proposal s at t = $(_seconds(t)) s, which is not " *
        "a number (§10.2)"))
end

# The clock at the end of a step offered `h` toward `t_next`, of which the
# backend accepted `h_accepted` from `t` (D-452): `t_next` when it took the whole
# offer, `t_limit` when a retry was clamped to it, and `t + h_accepted`
# otherwise, an end that lies on no lattice.
@inline _step_end(t, h, h_accepted, t_next, t_limit) =
    h_accepted == h ? oftype(t, t_next) :
    h_accepted == t_limit - t ? oftype(t, t_limit) : t + h_accepted

# The boundary's first act (D-157, §13.4): one pass over an accepted trial,
# immediately after the backend returns and before the commit, so nothing reads
# the state first — `frame!`'s bare path and every segment of a localized frame
# alike, which is why the site is the seam's framework side and not the frame
# loop. `ẋ` does not participate: a nonfinite derivative contaminates its own
# block's step result within that very step, so this is the same detection with
# the same attribution, and `ẋ` is integrator scratch besides.
@inline function _check_finite!(model::Model, x::Vector, k::Union{Nothing,Int})
    @inbounds for i in eachindex(x)
        isfinite(x[i]) || _nonfinite(model, x, i, k)   # the throw is the cold path
    end
    nothing
end

# The owner of `flat_index` and its leaf within that component's block, both
# read off the layout's `xblocks`. Thrown as a fail-fast `DiagnosticError`, which
# the catch site's species rule unwraps into the `StepError`'s `cause`.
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
        # end inside it (D-445); a bare `integrate!` rounds the clock onto the
        # frame top it ends at. The counters are the run's, which the model never
        # sees (D-317)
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

# --- reading and writing the table outside the loop ---------------------------
# Path-addressed, dictionary-driven, deliberately off the measured path: these
# are boundary-time operations, never called from inside a phase body. Paths are
# §8.6's canonical strings, and an assembly's own path addresses its faces —
# which resolve to the cells they derive from.

# Design: §7.3, §11.2, §14.4, Appendix B, D-317, D-437, D-440, D-488, D-511.
# A value read takes no leaf address (D-488). The name is looked up whole among
# the names the table holds at the path, never parsed (D-511); `signal_addr` in
# readers.jl resolves it. The simulation's method
# is behind the readers' gate, as `series` is (§11.3).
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
`signal(sim, "integrator")`. An input [face](@ref g-face) below the root holds
no signal of its own.

`signal`, [`state`](@ref) and [`modes`](@ref) are the
[value reads](@ref g-value-read). Each returns what one home holds, and Julia's
own access walks the value, as in `signal(sim, "plant", :pose).q[2]`. A
[selector](@ref g-selector) takes a [leaf address](@ref g-leaf-address) instead,
and [`gather`](@ref) evaluates one now.

The value follows the model's status. Before the first [`init!`](@ref) the
[stores](@ref g-store) hold their declared initial values and the table what the
build's [probe](@ref g-probe) evaluation left. At `:consistent` it holds a
settled [boundary](@ref g-boundary). After a throw it holds what the throw left,
so the read explains a failed `init!` or a failed [frame](@ref g-frame).

A path naming no component is refused as `PathResolution`, with the children of
the level it stopped at. Any other miss is refused as `ReadResolution`, a name
the table does not hold there or a name left out where the output
[contract](@ref g-contract) is named or at an assembly. Below the root, a name
that is an input of the component is refused with what feeds it, where the
signal can be read. At the root, a root input reads.

A simulation's `signal(sim, path, name)` reads its model's, and is refused as
`ServiceLifecycle` while the simulation runs. A published
[snapshot](@ref g-snapshot) serves a running simulation, as in
`signal(latest(sim), path, name)`.
"""
signal(model::Model, path::String, name::Union{Nothing,Symbol,AbstractString} = nothing) =
    gather_cell(model.exec.store, signal_addr(model.deployment.build, model.exec.act.layout, path, name))

# Design: §7.3, §14.4, Appendix B, D-317, D-440, D-488.
# A value read takes no leaf address (D-488): one leaf of a state is
# `get_state` through `gather`. The simulation's method is behind the readers'
# gate (§11.3).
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

The value follows the model's status. Before the first [`init!`](@ref) the
stores hold their declared initial values and the
[table](@ref g-signal-table) what the build's [probe](@ref g-probe) evaluation
left. At `:consistent` it holds a settled [boundary](@ref g-boundary). After a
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
    _tier(i) = model.deployment.build.structure.components[i].tier
    _decls(i) = declarations(model.deployment.build.structure.components[i].instance, _tier(i), T)
    x_offset = 0
    for i in 1:(ci-1)
        _tier(i) === CONTINUOUS && (x_offset += nleaves(typeof(_decls(i).x)))
    end
    reconstruct(typeof(_decls(ci).x), model.exec.xbuf, x_offset)
end

# Design: §7.3, §14.4, Appendix B, D-317, D-440, D-488, D-490.
# The simulation's method is behind the readers' gate (§11.3, D-488).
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

The value follows the model's status. Before the first [`init!`](@ref) the
stores hold their declared initial values. At `:consistent` they hold a settled
[boundary](@ref g-boundary). After a throw they hold what the throw left, so the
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

# Design: §11.2, §14.4, §14.9, §14.10, D-406, D-407, D-488.
# Every form resolves through readers.jl's `_resolve_entries` for a model at
# rest, the source `:model`, and walks each address as data, so none compiles a
# `Reader`: one evaluation cannot repay its codegen (D-488). A model at rest
# holds no derivative of its state, so `get_deriv` is refused as
# `:deriv_at_rest`. A tap set is its three read sets gathered in turn, the
# method linearize.jl's, where `Taps` is defined. The simulation's method is
# behind the readers' gate (§11.3).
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

The value follows the model's status. Before the first [`init!`](@ref) the
[stores](@ref g-store) hold their declared initial values and the
[table](@ref g-signal-table) what the build's [probe](@ref g-probe) evaluation
left. At `:consistent` it holds a settled [boundary](@ref g-boundary). After a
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

# The primitive a read names, or `nothing` at an assembly, which holds no store.
# A path naming no component is refused as `PathResolution` (D-440).
function _component_index(model::Model, call::Symbol, path::String)
    refuse_path(call, model.exec.act.layout.component_paths, path)
    findfirst(entry -> entry.path == path, model.deployment.build.structure.components)
end

# The one host of a stretch of model code (§13.4, D-441). `f(model)` runs the
# stretch on `model`, the model whose executor runs the code, a service's
# scratch included. `f` takes the model rather than closing over it, so a
# caller whose model's type is not inferred, a service's scratch, can pass a
# named function and build no closure per call. A throw out of it, an interrupt included, writes that model's status
# by the host, `:inconsistent` inside a frame and `:built` everywhere else,
# disarms its freshness flag, and is rethrown as the `StepError` built from that
# model's own cursor, the backtrace kept. The stretch starts with no component
# named, so a throw before the first dispatch names no stale one. The callers
# are the frame (frame.jl) as `:loop`, `init!`'s boundary zero and its nominal
# half as `:boundary_zero`, `overlay!`'s settling as `:overlay`, the inner
# restore as `:restore`, and the services' evaluations (trim.jl, linearize.jl)
# as `:trim` and `:linearize`. A service's stretch holds the calls that run model
# code and nothing else. Two never nest, since `_wrap_step` refuses a `StepError`.
@inline function _hosted(f, model::Model, entry_boundary::Int, host::Symbol)
    _clear_dispatch!(model.exec.cursor)   # a failed stretch left its failing stage there
    try
        f(model)
    catch err
        model.fresh = false
        @atomic :release model.status = host === :loop ? :inconsistent : :built
        rethrow(_wrap_step(model, entry_boundary, host, err))
    end
end

# The one `StepError` constructor (§13.4, D-059): the frame from the cursor, the
# clock at the failure, the frame-entry boundary as the replay pointer, the host
# its caller names, and the cause under the species rule below. Nothing inside
# the sequence throws a `StepError`, so one arriving here is an invariant firing,
# not a re-wrap. Its one caller is `_hosted` (above). It stays the only
# constructor.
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

# The species rule (§13.4, D-221): a fail-fast carrier thrown inside the
# sequence arrives as its diagnostic unwrapped — which is what lets a runtime
# check (§9.5's conformance failure, the nonfinite sweep) be a plain thrower
# of its kind while the catch site stays the only wrap. A collected carrier has
# no single kind and rides as the cause it is.
_species(::Model, err) = err
_species(::Model, err::DiagnosticError{<:Diagnostic}) = err.carried

# §13.2's bundle-field match at runtime (D-248): a `FieldError` whose type is the
# bundle the cursor's function received is the bundle-law diagnostic, classified
# as at the probe. Any other `FieldError` is the author's own and rides as the
# cause it is. `UserCodeFraming` gets no runtime arm: the carrier already names
# the frame and the function through the cursor.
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
    # By names, not by the exact type: the runtime bundle's value types differ
    # from the probe's at a non-nominal activation, and the names are the law's
    # invariant (§5.2). A withheld face read off the `u` of `y_feedthrough`
    # matches that `u`'s names, the faces the stage receives (§8.2).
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

# The fingerprint off the model, one function for its two sides: the take
# writes it into the checkpoint and the check compares against it, since two
# spellings of one fingerprint would be a silent way for a restore to pass.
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
# The stores are copied by value, being isbits (D-231). A `t*` abandon leaves
# the clock inside the frame, and the model steps whole frames, so a state taken
# there would have no next frame to continue on. The state holds the flat state
# buffer, the `s` and `m` stores and the whole signal table. It also holds the
# event priors and the stepper's carried state. It holds the clock's `t` and
# `t₀`, and the fingerprint. A
# model's state is not a condition and enters no condition expression.
"""
    checkpoint(model::Model{T}) -> ModelState{T}

Return the model's state at the [frame top](@ref g-frame) its clock rests on.

The state is a [`ModelState`](@ref), whose docstring lists its fields. The
[stores](@ref g-store) are copied by value. `checkpoint(sim)` wraps the same
state with the run's frame index and [boundary](@ref g-boundary) ordinal.

[`restore!`](@ref) puts it back, and [`overlay!`](@ref) writes a
[condition](@ref g-condition) onto a model at rest.

`checkpoint` is legal while the model is `:consistent`, after [`init!`](@ref),
`overlay!` or a restore, until a throw writes another status. After an
`InterruptException` inside a frame the model is `:inconsistent`, as after any
other throw there. It is refused as `ServiceLifecycle` at `:built` or
`:inconsistent`. It is refused as `CheckpointMidFrame` with the clock off a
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
    ModelState{T}(copy(exec.xbuf), s, m, capture_stores(exec.store), copy(exec.events.prior),
                  checkpoint_stepper(exec.stepper), clock.t, clock.t₀, model.deployment,
                  _fingerprint(model))
end

# The rest a `checkpoint` reads and an `overlay!` writes on (§12.6, D-274,
# D-429): the status `:consistent`, and the clock on a frame top. A frame top is
# exactly the time the loop writes there, `_grid_time` in the clock's scalar,
# and `_frames_to` names the frame the clock sits inside. Returns the frame.
function _assert_at_rest(model::Model, op::Symbol)
    model_status = @atomic :acquire model.status
    model_status === :consistent || throw(DiagnosticError(ServiceLifecycle(
        op = op, status = model_status, legal = [:consistent])))
    clock = model.exec.clock
    k = _frames_to(model.deployment, clock.t, clock.t₀)
    t_frame = _grid_time(model, k)
    clock.t == oftype(clock.t, t_frame) ||
        throw(DiagnosticError(CheckpointMidFrame(t = _seconds(clock.t), t_frame = t_frame,
                                                 frame = k)))
    k
end

# The fingerprint check the restoring doors and replay's entry pass share (§12.6,
# §12.7): the structural fingerprint compared field for field, then the two
# deployments as *values*, one `==` as D-254 asks, with `_walk_deployment!`
# (trace.jl) as its explanation. The clock is restored, never compared.
function _check_checkpoint!(diags::Vector{Diagnostic}, model::Model, model_state::ModelState)
    target = _fingerprint(model)
    recorded = model_state.layout
    recorded.sizes == target.sizes ||
        push!(diags, CheckpointMismatch(what = :store, name = :sizes,
                                        expected = recorded.sizes, found = target.sizes))
    recorded.paths == target.paths ||
        push!(diags, CheckpointMismatch(what = :store, name = :paths,
                                        expected = recorded.paths, found = target.paths))
    recorded.root_faces == target.root_faces ||
        push!(diags, CheckpointMismatch(what = :root_input,
                                        expected = recorded.root_faces,
                                        found = target.root_faces))
    # the per-component store types, only where the path lists agree on what a
    # component *index* means — otherwise the comparison would be by position
    # between two different models, and the path mismatch above is the honest fact
    if recorded.paths == target.paths
        for (i, path) in enumerate(target.paths)
            # the `x` type fixes the block's width and what each position holds
            recorded.xtypes[i] === target.xtypes[i] ||
                push!(diags, CheckpointMismatch(what = :store, path = path, name = :x,
                                                expected = recorded.xtypes[i],
                                                found = target.xtypes[i]))
            recorded.stypes[i] === target.stypes[i] ||
                push!(diags, CheckpointMismatch(what = :store, path = path, name = :s,
                                                expected = recorded.stypes[i],
                                                found = target.stypes[i]))
            recorded.mtypes[i] === target.mtypes[i] ||
                push!(diags, CheckpointMismatch(what = :store, path = path, name = :m,
                                                expected = recorded.mtypes[i],
                                                found = target.mtypes[i]))
        end
        recorded.addrs == target.addrs || _check_addresses!(diags, recorded.addrs, target.addrs)
        recorded.events == target.events ||
            push!(diags, CheckpointMismatch(what = :store, name = :events,
                                            expected = recorded.events, found = target.events))
    end
    model_state.deployment == model.deployment ||
        _walk_deployment!(diags, model_state.deployment, model.deployment)
    nothing
end

# The grid check every restore door shares (§12.6, D-319): the frame the state's
# clock sits inside, on its own origin and stride, by the arithmetic
# `checkpoint(model)` uses, a clock before `t₀` sitting in frame 0, and the
# clock exactly that frame's top in the state's scalar. Returns the frame.
function _check_grid!(diags::Vector{Diagnostic}, model_state::ModelState)
    t, t₀, deployment = model_state.t, model_state.t₀, model_state.deployment
    # A hand-built state may carry an origin no door accepted, so it is checked
    # as `init!` checks one (D-457).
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
# The mismatches are collected into one throw before any write. A state taken at
# another scalar is refused by dispatch.
"""
    restore!(model::Model{T}, model_state::ModelState{T};
             hooks::FrameHooks = NoHooks()) -> Nothing

Restore a model state into the model, and settle the restored
[boundary](@ref g-boundary) through the hooks.

`restore!` puts back a state that [`checkpoint`](@ref) took. It copies the state
back, settles the restored boundary through `settled!(hooks)`, and writes the
status `:consistent` last. No [boundary zero](@ref g-boundary-zero) runs. No
event [prior](@ref g-prior) resets either. The call accepts any status, so a
fresh `:built` model of the same deployment can take a state another model
produced.

A state whose [fingerprint](@ref g-fingerprint) or deployment does not match
this model is refused as `CheckpointMismatch`. One whose clock is off its own
grid is refused as `CheckpointMidFrame`. One built by hand, with an origin the
clock's integers cannot carry, is refused as `ArgumentInvalid`. All the
mismatches come in one throw before any write. A state taken at another scalar
type is refused as `CheckpointMismatch` too. A model claimed by a
[`Simulation`](@ref) is refused as `ArgumentInvalid`.

A throw inside the copy or the settling returns the status to `:built` and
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

# A state taken on a model at another scalar (D-319).
restore!(::Model{T}, ::ModelState{S}; kw...) where {T,S} =
    throw(DiagnosticError(CheckpointMismatch(what = :scalar, expected = S, found = T)))

# The inner restore, ungated, which the door above and the simulation's door
# body call (D-318, D-319), in `init!`'s shape: the state copied back, the
# restored boundary settled through `settled!(hooks)`, whose return nothing
# reads here, and the status written `:consistent` last. Both are a stretch
# hosted with host `:restore`, an interrupt included, which returns the model to
# `:built` as a throw inside `init!`'s or `overlay!`'s settling does. The pointer
# is the frame the state stands at, on the grid the door has checked.
function _restore_state!(model::Model, model_state::ModelState; hooks::FrameHooks = NoHooks())
    k = _frames_to(model_state.deployment, model_state.t, model_state.t₀)
    @atomic :release model.status = :built   # the door's first write (D-441)
    _hosted(model, k, :restore) do model      # a restore runs no component
        _restore_state!(model.exec, model_state)
        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)
    end
    @atomic :release model.status = :consistent
    nothing
end
