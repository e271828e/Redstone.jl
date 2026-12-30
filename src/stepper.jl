# The stepper seam (§10.2, §10.4, D-017, D-442, D-449, D-452), what every Runge–Kutta
# backend shares, and the one explicit stepper that `RK4`, `Heun`, `BS3` and `DP5` bind
# to, each by its tableau. A backend is the token `deployment.jl` records and the stepper
# it binds to here at `Model` construction. The Model's side of the seam is in
# `model.jl`, and the implicit stepper is `rosenbrock.jl`'s.

# Design: §10.2, D-156, D-452, D-595, D-604.
# The `executor` that a call takes is the one the stepper was bound to, and nothing checks it.
# Its state is never empty in `open_substep!`, `start!` and `attempt!`.
abstract type AbstractStepper end

# Design: §10.2, D-442, D-449, D-595.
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

# Design: §10.2, §10.3, D-447, D-452, D-596, D-597, D-604.
# No default, which would leave an old start in silence. It writes neither the state buffer nor
# the clock, since nothing puts them back after it. A backend that evaluates the model there
# enters a phase of its own first, as `Rodas5P` does.
"""
Keep the substep's start, `(xₙ, ẋₙ)` in the buffers of `executor`, and return `nothing` or, at any
scalar, a `Vector{Float64}` of the partials read as zero, one per entry of the state, finite for none.
"""
function open_substep! end

# Design: §10.2, D-452, D-590, D-604.
# No default, which would leave the first step unbounded in silence. The Model calls it while
# `propose` is `Inf`, never under fixed steps. It takes the state buffer and the clock as
# scratch, and the Model puts them back, the state from `start_point` after the call.
"""
Set a run's first proposal, no longer than `h_limit` seconds, from the substep's start and the
model evaluated no more than `reach` seconds ahead of it.
"""
function start! end

# Design: §10.2, D-452, D-460, D-534, D-604.
# It finds the state buffer and the clock at the substep's start, and may use both as
# scratch, since the Model rewrites them. A method that proposes nothing must always accept.
"""
Try a step of length `h` from the start that `open_substep!` kept, write its end state into the
vector `end_point` returns, and return whether the backend accepts this `attempt`-th attempt.
"""
function attempt! end

# Design: §10.2, D-452.
# A notice arrives as its boundary settles, so a checkpoint there holds its
# effect. Two notices before a step must act as one.
"""The notice that the next step starts at a discontinuity."""
discontinuity!(::AbstractStepper) = nothing

# Design: §10.2, §10.4, D-452, D-534, D-604.
# It stands from `open_substep!` on, in the backend's own vectors, which may be others after each
# of `open_substep!`, `start!` and `attempt!`. So they are read after a call, never across one.
"""The pair `(xₙ, ẋₙ)` at the start of the substep."""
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

# Design: §9.7, D-556, D-595.
"""Compile the chunks that the backend walks beside the model's, for a door."""
_compile_chunks!(::AbstractStepper) = nothing

# Design: §10.2, D-452.
# A default would let a forgotten method carry one run's proposal into the next.
"""Put the backend's carried state back as it was bound."""
function reset_stepper! end

# --- the Runge–Kutta methods (§10.2, D-442, D-461) ------------------------------

# Design: §10.2, D-442, D-461, D-589, D-594.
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
# Steinebach's Rosenbrock method 5(4), BIT Numerical Mathematics 63:27, 2023. Its stages
# carry the step's length and solve, with a row of `d` for each power of the dense output,
# `(I/(hγ) − J)·kᵢ = f(t + cᵢh, x₀ + Σⱼ aᵢⱼkⱼ) + Σⱼ gᵢⱼkⱼ/h + h·c_tᵢ·∂f/∂t`.
_tableau(::Type{Rodas5P}) =
    (γ = 0.21193756319429014,
     c = (0, 0.6358126895828704, 0.4095798393397535, 0.9769306725060716, 0.4288403609558664, 1, 1, 1),
     a = ((), (3.0,), (2.849394379747939, 0.45842242204463923),
          (-6.954028509809101, 2.489845061869568, -10.358996098473584),
          (2.8029986275628964, 0.5072464736228206, -0.3988312541770524, -0.04721187230404641),
          (-7.502846399306121, 2.561846144803919, -11.627539656261098, -0.18268767659942256,
           0.030198172008377946),
          (-7.502846399306121, 2.561846144803919, -11.627539656261098, -0.18268767659942256,
           0.030198172008377946, 1),
          (-7.502846399306121, 2.561846144803919, -11.627539656261098, -0.18268767659942256,
           0.030198172008377946, 1, 1)),
     g = ((), (-14.155112264123755,), (-17.97296035885952, -2.859693295451294),
          (147.12150275711716, -1.41221402718213, 71.68940251302358),
          (165.43517024871676, -0.4592823456491126, 42.90938336958603, -5.961986721573306),
          (24.854864614690072, -3.0009227002832186, 47.4931110020768, 5.5814197821558125,
           -0.6610691825249471),
          (30.91273214028599, -3.1208243349937974, 77.79954646070892, 34.28646028294783,
           -19.097331116725623, -28.087943162872662),
          (37.80277123390563, -3.2571969029072276, 112.26918849496327, 66.9347231244047,
           -40.06618937091002, -54.66780262877968, -9.48861652309627)),
     c_t = (0.21193756319429014, -0.42387512638858027, -0.3384627126235924, 1.8046452872882734,
            2.325825639765069, 0, 0, 0),
     b = (-7.502846399306121, 2.561846144803919, -11.627539656261098, -0.18268767659942256,
          0.030198172008377946, 1, 1, 1), scale = 1,
     e = (0, 0, 0, 0, 0, 0, 0, 1),
     d = ((25.948786856663858, -2.5579724845846235, 10.433815404888879, -2.3679251022685204,
           0.524948541321073, 1.1241088310450404, 0.4272876194431874, -0.17202221070155493),
          (-9.91568850695171, -0.9689944594115154, 3.0438037242978453, -24.495224566215796,
           20.176138334709044, 15.98066361424651, -6.789040303419874, -6.710236069923372),
          (11.419903575922262, 2.8879645146136994, 72.92137995996029, 80.12511834622643,
           -52.072871366152654, -59.78993625266729, -0.15582684282751913, 4.883087185713722)))

# Design: §10.2, D-461, D-589, D-594.
"""
An embedded pair's `order`, the higher of its two, its control's gains on the step's error and
on the last accepted one's, and the attempt from which a rejection shrinks the step the most.
"""
_control_constants(::Type{BS3}) =
    (order = 3, pi_error = 0.7 / 3, pi_memory = 0.4 / 3, strongest_from = typemax(Int))
_control_constants(::Type{DP5}) =
    (order = 5, pi_error = 0.17, pi_memory = 0.04, strongest_from = typemax(Int))
# After a tick a stiff method's error hardly falls until the step resolves the fast state,
# so its estimate alone would spend the attempt budget.
_control_constants(::Type{Rodas5P}) =
    (order = 5, pi_error = 0.7 / 5, pi_memory = 0.4 / 5, strongest_from = 2)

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

"""
A stepper of the method `A` with `S` stages, in the fields `x₀`, `k`, `xnext` and
`control`, a `StepController` or `nothing` under fixed steps.
"""
abstract type RungeKuttaStepper{A,T,S} <: AbstractStepper end

end_point(stepper::RungeKuttaStepper) = stepper.xnext

propose((; control)::RungeKuttaStepper) = control === nothing ? nothing : control.proposal
checkpoint_stepper((; control)::RungeKuttaStepper) =
    control === nothing ? nothing : (control.proposal, control.memory)
function restore_stepper!((; control)::RungeKuttaStepper, carried)
    control === nothing || ((control.proposal, control.memory) = carried)
    nothing
end
reset_stepper!(stepper::RungeKuttaStepper) = restore_stepper!(stepper, (Inf, 0.0))
discontinuity!((; control)::RungeKuttaStepper) = (control === nothing || (control.memory = 0.0); nothing)

"""The stepper of the explicit method `A`."""
struct RKStepper{A,T,S,C<:Union{Nothing,StepController}} <: RungeKuttaStepper{A,T,S}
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

function open_substep!(stepper::RKStepper, executor::Executor)
    (x₀, k₁) = start_point(stepper)
    copyto!(x₀, executor.xbuf); copyto!(k₁, executor.ẋbuf)
    nothing
end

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

# The first stage is the start's derivative, never the last stage of the step before, since a
# boundary may move the state or the table (§10.3).
@generated function attempt!(stepper::RKStepper{A,T,S}, executor::Executor, h, attempt::Int) where {A,T,S}
    (; c, a, b, scale, e) = _tableau(A)
    stages = Expr[]
    for s in 2:S::Int
        push!(stages, _combined(:x, a[s], :h))
        a[s] == b && push!(stages, :(copyto!(xnext, x)))     # the last stage sits at the end state
        push!(stages, :(clock.t = t + $(c[s]) * h), :(evaluate!(executor)), :(copyto!(k[$s], ẋ)))
    end
    a[S] == b || push!(stages, _combined(:xnext, b, :(h / $scale)))
    quote
        (; x₀, k, xnext) = stepper
        x, ẋ, clock = executor.xbuf, executor.ẋbuf, executor.clock
        t = clock.t
        $(stages...)
        $(e === nothing ? true :
          :(_decide!(stepper, _seconds(h), _scaled_error(stepper, _seconds(h)), attempt)))
    end
end

# Design: §14.10, D-461.
# Over the values alone. `max` keeps a `NaN`.
"""
The largest error estimate of the last attempt over its scale, `Inf` past a nonfinite
state, with `h` what the stages' weights leave out, the step's length or 1.
"""
@generated function _scaled_error(stepper::RungeKuttaStepper{A}, h::Float64) where {A}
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

# Design: §10.2, D-461, D-589, D-594.
"""
Accept or reject the attempt of length `h`, the step's `attempt`-th, and set the next
proposal.
"""
function _decide!(stepper::RungeKuttaStepper{A}, h::Float64, scaled_error::Float64, attempt::Int) where {A}
    control = stepper.control
    (; order, pi_error, pi_memory, strongest_from) = _control_constants(A)
    if !isfinite(scaled_error) || scaled_error > 1
        shrink = isfinite(scaled_error) && attempt < strongest_from ?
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
function start!(stepper::RungeKuttaStepper{A}, executor::Executor, reach::Float64, h_limit::Float64) where {A}
    (x₀, k₁) = start_point(stepper)
    (; control) = stepper
    (; reltol, abstol) = control::StepController
    x, ẋ, clock = executor.xbuf, executor.ẋbuf, executor.clock
    order = _control_constants(A).order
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
    evaluate!(executor)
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
