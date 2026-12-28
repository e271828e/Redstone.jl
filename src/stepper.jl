# The stepper seam (§10.2, §10.4, D-017, D-442, D-449, D-452) and the one
# explicit Runge–Kutta stepper that `RK4`, `Heun`, `BS3` and `DP5` bind to, each by
# its tableau. A backend is the token `deployment.jl` records and the stepper it
# binds to here at `Model` construction. The Model's side of the
# seam is `integrate_substep!` in `model.jl`.

abstract type AbstractStepper end

# Design: §10.2, D-442, D-449.
"""The stepper `algorithm` binds to for the model of `deployment` that `executor` runs."""
function bind_stepper end

# Design: §10.2, D-449, D-452, D-460.
# A default would let a forgotten method change the stepping rule silently.
# The Model asks again after every rejected attempt (see `integrate_substep!`), and
# the answer is then no longer than the attempt, or a retry could cross `land_at`.
"""
The length in seconds the backend asks for its next attempt, or `nothing` for a
method that proposes none.
"""
function propose end

# Design: §10.2, D-452, D-590.
# No default, which would leave the first step unbounded in silence. The Model calls it
# while `propose` is `Inf`, never under fixed steps. As an attempt does, it takes the
# state buffer and the clock as scratch, and leaves its start in `start_point`.
"""
Set a run's first proposal, no longer than `h_limit`, from the model at the clock,
evaluated no more than `reach` ahead. Both are in seconds.
"""
function start! end

# Design: §10.2, D-452, D-460, D-534.
# The state is never empty. A backend may use the state buffer and the clock as
# scratch, and the Model rewrites both. A method that proposes nothing must
# always accept.
"""
Try a step of length `h` from the clock, write its end state into the trial
vector `end_point` returns, and return whether the backend accepts it.
"""
function attempt! end

# Design: §10.2, D-452.
# A notice arrives as its boundary settles, so a checkpoint there holds its
# effect. Two notices before a step must act as one.
"""The notice that the next step starts at a discontinuity."""
discontinuity!(::AbstractStepper) = nothing

# Design: §10.2, §10.4, D-452, D-534.
# It returns the backend's own vectors, which may be others after each attempt,
# so the step, `dense!` and the Model's discard of a rejected attempt read
# them after the attempt, never across one.
"""The pair `(xₙ, ẋₙ)` at the start of the last attempt."""
function start_point end

# Design: §10.2, §10.4, D-452, D-534.
# It returns the backend's own vector, which may be another after each attempt,
# so the step and `dense!` read it after the attempt, never across one.
"""
The backend's own vector for the end of the last attempt, accepted or not, which
the Model commits on acceptance.
"""
function end_point end

# Design: §12.6, D-274, D-452.
# The value is immutable, since a detached state shares it. A restore raises no
# notice, so the restored run proposes what the original did. A default would
# let a forgotten pair lose the backend's state at a restore silently.
"""
The value the backend carries from one step to the next, which `restore_stepper!`
writes back.
"""
function checkpoint_stepper end
function restore_stepper! end

# Design: §10.2, D-452.
# A default would let a forgotten method carry one run's proposal into the next.
"""Put the backend's carried state back as it was bound."""
function reset_stepper! end

# --- the explicit Runge–Kutta methods (§10.2, D-442, D-461) ---------------------

# Design: §10.2, D-442, D-461, D-589.
# Only generators read these, at compile time, and a generator calls only
# methods defined above it. `b` is stated over `scale`, for the textbook rounding.
"""
A method's tableau: the nodes `c`, the stages' weights `a`, the end's `b` over `scale`,
an embedded pair's `e = b − b̂` or `nothing`, and `d` of a dense output of its own.
"""
_tableau(::Type{RK4}) = (c = (0, 1 / 2, 1 / 2, 1), a = ((), (1 / 2,), (0, 1 / 2), (0, 0, 1)),
                         b = (1, 2, 2, 1), scale = 6, e = nothing)
_tableau(::Type{Heun}) = (c = (0, 1), a = ((), (1,)), b = (1, 1), scale = 2, e = nothing)
# Bogacki–Shampine 3(2)
_tableau(::Type{BS3}) = (c = (0, 1 / 2, 3 / 4, 1),
                         a = ((), (1 / 2,), (0, 3 / 4), (2 / 9, 1 / 3, 4 / 9)),
                         b = (2 / 9, 1 / 3, 4 / 9), scale = 1,
                         e = (-5 / 72, 1 / 12, 1 / 9, -1 / 8))
# Dormand–Prince 5(4)
_tableau(::Type{DP5}) = (c = (0, 1 / 5, 3 / 10, 4 / 5, 8 / 9, 1, 1),
                         a = ((), (1 / 5,), (3 / 40, 9 / 40), (44 / 45, -56 / 15, 32 / 9),
                              (19372 / 6561, -25360 / 2187, 64448 / 6561, -212 / 729),
                              (9017 / 3168, -355 / 33, 46732 / 5247, 49 / 176, -5103 / 18656),
                              (35 / 384, 0, 500 / 1113, 125 / 192, -2187 / 6784, 11 / 84)),
                         b = (35 / 384, 0, 500 / 1113, 125 / 192, -2187 / 6784, 11 / 84), scale = 1,
                         e = (71 / 57600, 0, -71 / 16695, 71 / 1920, -17253 / 339200, 22 / 525, -1 / 40),
                         d = (-12715105075 / 11282082432, 0, 87487479700 / 32700410799,
                              -10690763975 / 1880347072, 701980252875 / 199316789632,
                              -1453857185 / 822651844, 69997945 / 29380423))

# Design: §10.2, D-461, D-589.
"""
An embedded pair's `order`, the higher of its two, and the gains of its control
on the step's error, `pi_error`, and on the last accepted step's, `pi_memory`.
"""
_control_constants(::Type{BS3}) = (order = 3, pi_error = 0.7 / 3, pi_memory = 0.4 / 3)
_control_constants(::Type{DP5}) = (order = 5, pi_error = 0.17, pi_memory = 0.04)

# Design: §10.2, §14.10, D-461, D-589, D-590.
# These and each method's gains are OrdinaryDiffEq's defaults. Two departures take
# the elementary factor `SAFETY·err^(-1/order)`: after a rejection, where it takes
# `err^(-pi_error)`, and with no history, where it starts from the memory floor.
const STEP_SAFETY = 0.9
const STEP_GROWTH = 10.0
const STEP_SHRINK = 0.2
const STEP_STRONGEST = 0.2
const STEP_MEMORY_FLOOR = 1e-4     # an exact step leaves the proposal finite

# Hairer's two fractions for the first step, and that of MATLAB's `ode23`.
const STEP_START_PROBE = 0.01      # the state's change over the probe, of its scale
const STEP_START_ERROR = 0.01      # the first step's error, of the tolerance
const STEP_START_FRACTION = 0.8    # the state's change over that step, of `reltol^(1/order)`

# `memory` is `0.0` for no history. The proposal is finite after `start!` and after any
# attempt, so `Inf` marks a stepper with neither since binding or `reset_stepper!`.
"""The tolerances of an embedded pair and what its proportional-integral control carries."""
mutable struct StepController
    const reltol::Float64
    const abstol::Float64
    proposal::Float64
    memory::Float64
end

"""The stepper of the method `A`, `control` a `StepController` or `nothing` under fixed steps."""
struct RKStepper{A,T,S,C<:Union{Nothing,StepController}} <: AbstractStepper
    x₀::Vector{T}
    k::NTuple{S,Vector{T}}
    xnext::Vector{T}
    control::C
end
function RKStepper{A}(::Type{T}, n_x::Int, control) where {A,T}
    S = length(_tableau(A).c)
    stepper_type = RKStepper{A,T,S,typeof(control)}
    # `S` is unknown where `A` is (see `_as_type`)
    invokelatest(stepper_type, zeros(T, n_x), ntuple(_ -> zeros(T, n_x), S), zeros(T, n_x),
                 control)::stepper_type
end
bind_stepper(::A, ::Deployment, executor::Executor{T}) where {A<:Union{RK4,Heun},T} =
    RKStepper{A}(T, length(executor.xbuf), nothing)
bind_stepper(algorithm::A, ::Deployment, executor::Executor{T}) where {A<:Union{BS3,DP5},T} =
    RKStepper{A}(T, length(executor.xbuf), StepController(algorithm.reltol, algorithm.abstol, Inf, 0.0))

start_point(stepper::RKStepper) = (stepper.x₀, first(stepper.k))
end_point(stepper::RKStepper) = stepper.xnext

propose((; control)::RKStepper) = control === nothing ? nothing : control.proposal
checkpoint_stepper((; control)::RKStepper) =
    control === nothing ? nothing : (control.proposal, control.memory)
function restore_stepper!((; control)::RKStepper, carried)
    control === nothing || ((control.proposal, control.memory) = carried)
    nothing
end
reset_stepper!(stepper::RKStepper) = restore_stepper!(stepper, (Inf, 0.0))
discontinuity!((; control)::RKStepper) = (control === nothing || (control.memory = 0.0); nothing)

"""The sum of the stages `k` at `i` under `weights`, the zero ones left out."""
function _stage_sum(weights, value = identity)
    terms = Expr[]
    for (j, w) in enumerate(weights)
        w == 0 || push!(terms, :($w * $value(k[$j][i])))
    end
    Expr(:call, :+, terms...)
end

# A lone stage takes its weight into `h` first, and several take `h` last.
# Another grouping changes the trajectories' bits.
"""The loop writing `x₀ + h·Σⱼ wⱼ·kⱼ` into `target`."""
function _combined(target::Symbol, weights, h)
    used = findall(!iszero, weights)
    lone = length(used) == 1
    slope = lone ? :(k[$(only(used))][i]) : _stage_sum(weights)
    quote
        step = $(lone ? :($(weights[only(used)]) * $h) : h)
        @inbounds for i in eachindex($target)
            $target[i] = x₀[i] + step * $slope
        end
    end
end

# The next step evaluates its first stage again, since a boundary may move the
# state or the table (§10.3).
@generated function attempt!(stepper::RKStepper{A,T,S}, model::Model, h) where {A,T,S}
    (; c, a, b, scale, e) = _tableau(A)
    stages = Expr[]
    for s in 2:S::Int
        push!(stages, _combined(:x, a[s], :h))
        a[s] == b && push!(stages, :(copyto!(xnext, x)))     # the last stage sits at the end state
        push!(stages, :(clock.t = t + $(c[s]) * h), :(evaluate!(model)), :(copyto!(k[$s], ẋ)))
    end
    a[S] == b || push!(stages, _combined(:xnext, b, :(h / $scale)))
    quote
        (; x₀, k, xnext) = stepper
        x, ẋ, clock = model.executor.xbuf, model.executor.ẋbuf, model.executor.clock
        t = clock.t
        copyto!(x₀, x)
        evaluate!(model); copyto!(k[1], ẋ)
        $(stages...)
        $(e === nothing ? true : :(_decide!(stepper, _seconds(h), _scaled_error(stepper, _seconds(h)))))
    end
end

# Design: §14.10, D-461.
# Over the values alone. `max` keeps a `NaN`.
"""The largest error estimate of the last attempt over its scale, `Inf` past a nonfinite state."""
@generated function _scaled_error(stepper::RKStepper{A}, h::Float64) where {A}
    quote
        (; x₀, k, xnext, control) = stepper
        scaled_error = 0.0
        @inbounds for i in eachindex(xnext)
            x₁ = _seconds(xnext[i])
            estimate = h * $(_stage_sum(_tableau(A).e, _seconds))
            scale = control.abstol + control.reltol * max(abs(_seconds(x₀[i])), abs(x₁))
            scaled_error = max(scaled_error, abs(estimate) / scale)
            isfinite(x₁) || (scaled_error = Inf)
        end
        scaled_error
    end
end

# Design: §10.2, D-461, D-589.
"""Accept or reject the attempt of length `h`, and set the next proposal."""
function _decide!(stepper::RKStepper{A}, h::Float64, scaled_error::Float64) where {A}
    control = stepper.control
    (; order, pi_error, pi_memory) = _control_constants(A)
    if !isfinite(scaled_error) || scaled_error > 1
        shrink = isfinite(scaled_error) ?
                 max(STEP_STRONGEST, STEP_SAFETY * scaled_error^(-1 / order)) : STEP_STRONGEST
        control.proposal = h * shrink
        return false
    end
    factor = control.memory == 0.0 ? STEP_SAFETY * scaled_error^(-1 / order) :
             STEP_SAFETY * scaled_error^-pi_error * control.memory^pi_memory
    control.proposal = h * clamp(factor, STEP_SHRINK, STEP_GROWTH)
    control.memory = max(scaled_error, STEP_MEMORY_FLOOR)
    true
end

# Design: §10.2, §14.10, D-461, D-589, D-590.
# Hairer's estimate, with a least scale of `abstol/reltol` for his fixed times. Where the
# start's derivative is not finite it proposes zero, and the floor's attempt reports it.
# Where only the probe's is not, it takes the bound of MATLAB's `ode23`.
function start!(stepper::RKStepper{A,T,S,StepController}, model::Model, reach::Float64,
                h_limit::Float64) where {A,T,S}
    (; x₀, k, control) = stepper
    (; reltol, abstol) = control
    x, ẋ, clock = model.executor.xbuf, model.executor.ẋbuf, model.executor.clock
    k₁, order = first(k), _control_constants(A).order
    copyto!(x₀, x)
    evaluate!(model); copyto!(k₁, ẋ)
    rate = slope = 0.0
    @inbounds for i in eachindex(x₀)
        size, speed = abs(_seconds(x₀[i])), abs(_seconds(k₁[i]))
        rate = max(rate, speed / max(size, abstol / reltol))
        slope = max(slope, speed / (abstol + reltol * size))
    end
    if !isfinite(rate)
        control.proposal = 0.0
        return nothing
    end
    probe = min(STEP_START_PROBE / rate, reach)
    @inbounds for i in eachindex(x)
        x[i] = x₀[i] + probe * k₁[i]
    end
    clock.t += probe
    evaluate!(model)
    @inbounds for i in eachindex(x₀)
        change = abs(_seconds(ẋ[i]) - _seconds(k₁[i])) / probe
        slope = max(slope, change / (abstol + reltol * abs(_seconds(x₀[i]))))
    end
    h = isfinite(slope) ? min(1 / rate, (STEP_START_ERROR / slope)^(1 / order)) :
                          STEP_START_FRACTION * reltol^(1 / order) / rate
    control.proposal = min(h, h_limit)
    nothing
end

# Design: §10.2, D-534.
# The cubic Hermite is accurate to O(h⁴), so a backend of order above 4 needs
# its own method. A method never evaluates the model, since `ẋ₁` is the
# executor's `ẋbuf`, which an evaluation overwrites.
"""
Write x̂(θ) over the last accepted step of length `h′` into `x̂`, from the pair
`start_point` returns, `x₁ = end_point(stepper)` and the arrival derivative `ẋ₁`.
"""
function dense!(stepper::AbstractStepper, x̂, ẋ₁, θ::Float64, h′)
    (x₀, ẋ₀) = start_point(stepper)
    x₁ = end_point(stepper)
    θ² = θ * θ; θ³ = θ² * θ
    w_x₀ = 2θ³ - 3θ² + 1
    w_x₁ = 3θ² - 2θ³
    w_ẋ₀ = (θ³ - 2θ² + θ) * h′
    w_ẋ₁ = (θ³ - θ²) * h′
    @inbounds for i in eachindex(x̂)
        x̂[i] = w_x₀ * x₀[i] + w_ẋ₀ * ẋ₀[i] + w_x₁ * x₁[i] + w_ẋ₁ * ẋ₁[i]
    end
    nothing
end

# Design: §10.4, D-018, D-589.
# Hairer's fourth-order extension, the cubic Hermite plus `θ²(1−θ)²·h′·Σⱼ dⱼ·kⱼ`.
@generated function dense!(stepper::RKStepper{DP5}, x̂, ẋ₁, θ::Float64, h′)
    quote
        invoke(dense!, Tuple{AbstractStepper,Any,Any,Float64,Any}, stepper, x̂, ẋ₁, θ, h′)
        k = stepper.k
        w_k = (θ * (1 - θ))^2 * h′
        @inbounds for i in eachindex(x̂)
            x̂[i] += w_k * $(_stage_sum(_tableau(DP5).d))
        end
        nothing
    end
end
