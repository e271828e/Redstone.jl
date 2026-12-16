# The stepper seam (§10.2, §10.4, D-017, D-442, D-449, D-452) and its backends
# `RK4`, `Heun` and `BS3`. A backend is the token `deployment.jl` records and
# the stepper it binds to here at `Model` construction. The Model's side of the
# seam is `integrate_step!` in `model.jl`.

abstract type AbstractStepper end

# Design: §10.2, D-442, D-449.
"""The stepper `algorithm` binds to, its scratch over `n_x` scalars of type `T`."""
function bind_stepper end

# Design: §10.2, D-449, D-452, D-460.
# A default would let a forgotten method change the stepping rule silently.
# The Model asks again after every rejected attempt (see `integrate_step!`).
"""
The length in seconds the backend asks for its next attempt, or `nothing` for a
method that proposes none.
"""
function propose end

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
# so the frame loop, `dense!` and the Model's discard of a rejected attempt read
# them after the attempt, never across one.
"""The pair `(xₙ, ẋₙ)` at the start of the last attempt."""
function start_point end

# Design: §10.2, §10.4, D-452, D-534.
# It returns the backend's own vector, which may be another after each attempt,
# so the frame loop and `dense!` read it after the attempt, never across one.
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
The value the backend carries across a frame top, which `restore_stepper!`
writes back.
"""
function checkpoint_stepper end
function restore_stepper! end

# Design: §10.2, D-452.
# A default would let a forgotten method carry one run's proposal into the next.
"""Put the backend's carried state back as it was bound."""
function reset_stepper! end

# Design: §10.2, D-442, D-452.
"""The classical fourth-order Runge–Kutta method, `RK4`'s stepper."""
struct RK4Stepper{T} <: AbstractStepper
    x₀::Vector{T}
    k₁::Vector{T}
    k₂::Vector{T}
    k₃::Vector{T}
    k₄::Vector{T}
    xnext::Vector{T}
end
bind_stepper(::RK4, ::Type{T}, n_x::Int) where {T} =
    RK4Stepper{T}(ntuple(_ -> zeros(T, n_x), 6)...)

propose(::RK4Stepper) = nothing
checkpoint_stepper(::RK4Stepper) = nothing
restore_stepper!(::RK4Stepper, ::Nothing) = nothing
reset_stepper!(::RK4Stepper) = nothing

function attempt!(stepper::RK4Stepper, model::Model, h)
    exec = model.exec
    x, ẋ, xtrial = exec.xbuf, exec.ẋbuf, stepper.xnext
    (; x₀, k₁, k₂, k₃, k₄) = stepper
    t = exec.clock.t
    copyto!(x₀, x)

    evaluate!(model); copyto!(k₁, ẋ)
    _stage_point!(x, x₀, k₁, h / 2); exec.clock.t = t + h / 2
    evaluate!(model); copyto!(k₂, ẋ)
    _stage_point!(x, x₀, k₂, h / 2)
    evaluate!(model); copyto!(k₃, ẋ)
    _stage_point!(x, x₀, k₃, h); exec.clock.t = t + h
    evaluate!(model); copyto!(k₄, ẋ)

    @inbounds for i in eachindex(xtrial)
        xtrial[i] = x₀[i] + (h / 6) * (k₁[i] + 2k₂[i] + 2k₃[i] + k₄[i])
    end
    true
end

start_point(stepper::RK4Stepper) = (stepper.x₀, stepper.k₁)
end_point(stepper::RK4Stepper) = stepper.xnext

# Design: §10.2, D-442, D-452.
"""Heun's second-order method, the explicit trapezoidal rule, `Heun`'s stepper."""
struct HeunStepper{T} <: AbstractStepper
    x₀::Vector{T}
    k₁::Vector{T}
    k₂::Vector{T}
    xnext::Vector{T}
end
bind_stepper(::Heun, ::Type{T}, n_x::Int) where {T} =
    HeunStepper{T}(ntuple(_ -> zeros(T, n_x), 4)...)

propose(::HeunStepper) = nothing
checkpoint_stepper(::HeunStepper) = nothing
restore_stepper!(::HeunStepper, ::Nothing) = nothing
reset_stepper!(::HeunStepper) = nothing

function attempt!(stepper::HeunStepper, model::Model, h)
    exec = model.exec
    x, ẋ, xtrial = exec.xbuf, exec.ẋbuf, stepper.xnext
    (; x₀, k₁, k₂) = stepper
    t = exec.clock.t
    copyto!(x₀, x)

    evaluate!(model); copyto!(k₁, ẋ)
    _stage_point!(x, x₀, k₁, h); exec.clock.t = t + h
    evaluate!(model); copyto!(k₂, ẋ)

    @inbounds for i in eachindex(xtrial)
        xtrial[i] = x₀[i] + (h / 2) * (k₁[i] + k₂[i])
    end
    true
end

start_point(stepper::HeunStepper) = (stepper.x₀, stepper.k₁)
end_point(stepper::HeunStepper) = stepper.xnext

@inline function _stage_point!(x, x₀, k, h)
    @inbounds for i in eachindex(x)
        x[i] = x₀[i] + h * k[i]
    end
end

# Design: §10.2, §14.10, D-461.
# OrdinaryDiffEqCore's controller defaults at order 3. Two departures take the
# elementary factor `SAFETY·err^(-1/3)`: after a rejection, where it takes
# `err^(-PI_ERROR)`, and with no history, where it starts from the memory floor.
const BS3_SAFETY = 0.9
const BS3_GROWTH = 10.0
const BS3_SHRINK = 0.2
const BS3_STRONGEST = 0.2
const BS3_PI_ERROR = 0.7 / 3
const BS3_PI_MEMORY = 0.4 / 3
const BS3_MEMORY_FLOOR = 1e-4     # an exact step leaves the proposal finite
const BS3_START_FRACTION = 0.8

# The tableau. `E` is `b − b̂`, the third-order weights less the embedded ones.
const BS3_A21, BS3_A32 = 1 / 2, 3 / 4
const BS3_B1, BS3_B2, BS3_B3 = 2 / 9, 1 / 3, 4 / 9
const BS3_E1, BS3_E2, BS3_E3, BS3_E4 = -5 / 72, 1 / 12, 1 / 9, -1 / 8

# `memory` is `0.0` for no history. The proposal is finite after any attempt,
# so `Inf` marks the first attempt since binding or `reset_stepper!`.
"""The Bogacki–Shampine 3(2) pair, `BS3`'s stepper."""
mutable struct BS3Stepper{T} <: AbstractStepper
    const reltol::Float64
    const abstol::Float64
    const x₀::Vector{T}
    const k₁::Vector{T}
    const k₂::Vector{T}
    const k₃::Vector{T}
    const k₄::Vector{T}
    const xnext::Vector{T}
    proposal::Float64
    memory::Float64
end
bind_stepper(algorithm::BS3, ::Type{T}, n_x::Int) where {T} =
    BS3Stepper{T}(algorithm.reltol, algorithm.abstol, ntuple(_ -> zeros(T, n_x), 6)..., Inf, 0.0)

propose(stepper::BS3Stepper) = stepper.proposal
checkpoint_stepper(stepper::BS3Stepper) = (stepper.proposal, stepper.memory)
restore_stepper!(stepper::BS3Stepper, (proposal, memory)::Tuple{Float64,Float64}) =
    (stepper.proposal = proposal; stepper.memory = memory; nothing)
reset_stepper!(stepper::BS3Stepper) = (stepper.proposal = Inf; stepper.memory = 0.0; nothing)
discontinuity!(stepper::BS3Stepper) = (stepper.memory = 0.0; nothing)
start_point(stepper::BS3Stepper) = (stepper.x₀, stepper.k₁)
end_point(stepper::BS3Stepper) = stepper.xnext

# The fourth stage is paid at every attempt. The next step evaluates its first
# stage again, since a boundary may move the state or the table (§10.3).
function attempt!(stepper::BS3Stepper, model::Model, h)
    exec = model.exec
    x, ẋ, xtrial = exec.xbuf, exec.ẋbuf, stepper.xnext
    (; x₀, k₁, k₂, k₃, k₄, reltol, abstol) = stepper
    t = exec.clock.t
    starting = stepper.proposal == Inf      # the first attempt since `reset_stepper!`
    copyto!(x₀, x)

    evaluate!(model); copyto!(k₁, ẋ)
    _stage_point!(x, x₀, k₁, BS3_A21 * h); exec.clock.t = t + BS3_A21 * h
    evaluate!(model); copyto!(k₂, ẋ)
    _stage_point!(x, x₀, k₂, BS3_A32 * h); exec.clock.t = t + BS3_A32 * h
    evaluate!(model); copyto!(k₃, ẋ)
    @inbounds for i in eachindex(xtrial)
        xtrial[i] = x₀[i] + h * (BS3_B1 * k₁[i] + BS3_B2 * k₂[i] + BS3_B3 * k₃[i])
    end
    copyto!(x, xtrial); exec.clock.t = t + h
    evaluate!(model); copyto!(k₄, ẋ)

    # The error over the values alone (§14.10). `max` keeps a `NaN`.
    h_value = _seconds(h)
    scaled_error = 0.0
    @inbounds for i in eachindex(xtrial)
        x₁ = _seconds(xtrial[i])
        estimate = h_value * (BS3_E1 * _seconds(k₁[i]) + BS3_E2 * _seconds(k₂[i]) +
                              BS3_E3 * _seconds(k₃[i]) + BS3_E4 * _seconds(k₄[i]))
        scale = abstol + reltol * max(abs(_seconds(x₀[i])), abs(x₁))
        scaled_error = max(scaled_error, abs(estimate) / scale)
        isfinite(x₁) || (scaled_error = Inf)
    end
    if !isfinite(scaled_error) || scaled_error > 1
        shrink = isfinite(scaled_error) ? max(BS3_STRONGEST, BS3_SAFETY / cbrt(scaled_error)) :
                 BS3_STRONGEST
        stepper.proposal = h_value * shrink
        starting && (stepper.proposal = min(stepper.proposal, _starting_bound(stepper)))
        return false
    end
    factor = stepper.memory == 0.0 ? BS3_SAFETY / cbrt(scaled_error) :
             BS3_SAFETY * scaled_error^-BS3_PI_ERROR * stepper.memory^BS3_PI_MEMORY
    stepper.proposal = h_value * clamp(factor, BS3_SHRINK, BS3_GROWTH)
    stepper.memory = max(scaled_error, BS3_MEMORY_FLOOR)
    true
end

# Design: D-461.
"""
The starting bound of MATLAB's `ode23`, the step over which the first stage
changes the state by `START_FRACTION·reltol^(1/3)` of its scale, or `Inf`.
"""
function _starting_bound(stepper::BS3Stepper)
    (; x₀, k₁, reltol, abstol) = stepper
    least_scale = abstol / reltol
    rate = 0.0
    @inbounds for i in eachindex(x₀)
        rate = max(rate, abs(_seconds(k₁[i])) / max(abs(_seconds(x₀[i])), least_scale))
    end
    rate /= BS3_START_FRACTION * cbrt(reltol)
    rate > 0 ? 1 / rate : Inf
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
