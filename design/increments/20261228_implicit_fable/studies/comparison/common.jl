# Shared by the comparison probes. `Fixed(a)` runs an adaptive method's formula and always accepts.
# `ROS23` is the older report's method, moved onto the new tree's Jacobian and binding.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Printf
const R = Redstone
import Redstone: AbstractAlgorithm, AbstractStepper, AbstractComponent, Model, BS3, DP5, RK4, Rodas5P,
    bind_stepper, propose, proposes, attempt!, start!, start_point, end_point, checkpoint_stepper,
    restore_stepper!, reset_stepper!, discontinuity!, dense!, evaluate!, x_init, s_init, m_init, u_types,
    y_types, y_state, y_feedthrough, x_deriv, s_update, state_events, StateEvent, Group, Pinned, init!,
    step!, state, set, build, Deployment, StateJacobian, state_jacobian!, _factorize!, _solve!, _system!,
    RungeKuttaStepper, StepController, warnings, Executor, _tableau, _control_constants
import Redstone.Library: Freeze, Source, Fn

struct Fixed{A} <: AbstractAlgorithm; inner::A; end
struct Counted{A} <: AbstractAlgorithm; inner::A; end
mutable struct Wrapped{S,F} <: AbstractStepper; const inner::S; attempts::Int; rejected::Int; end
bind_stepper(a::Fixed, d::Deployment, e::Executor) = (s = bind_stepper(a.inner, d, e); Wrapped{typeof(s),true}(s, 0, 0))
bind_stepper(a::Counted, d::Deployment, e::Executor) = (s = bind_stepper(a.inner, d, e); Wrapped{typeof(s),false}(s, 0, 0))
proposes(::Fixed) = false
proposes(a::Counted) = proposes(a.inner)
propose(::Wrapped{S,true}) where {S} = nothing
propose(s::Wrapped{S,false}) where {S} = propose(s.inner)
for f in (:checkpoint_stepper, :reset_stepper!, :discontinuity!, :start_point, :end_point)
    @eval $f(s::Wrapped) = $f(s.inner)
end
start!(s::Wrapped, m, r, h) = start!(s.inner, m, r, h)
restore_stepper!(s::Wrapped, c) = restore_stepper!(s.inner, c)
dense!(s::Wrapped, x̂, ẋ₁, θ::Float64, h′) = dense!(s.inner, x̂, ẋ₁, θ, h′)
function attempt!(s::Wrapped{S,F}, m::Model, h) where {S,F}
    s.attempts += 1
    ok = attempt!(s.inner, m, h)
    ok || (s.rejected += 1)
    F || ok
end

struct ROS23 <: AbstractAlgorithm; reltol::Float64; abstol::Float64; end
ROS23(; reltol = 1e-3, abstol = 1e-6) = ROS23(reltol, abstol)
proposes(::ROS23) = true
struct R23{T,J} <: RungeKuttaStepper{ROS23,T,3}
    x₀::Vector{T}; ẋ₀::Vector{T}; ẋₜ::Vector{T}; F₁::Vector{T}
    k::NTuple{3,Vector{T}}; xnext::Vector{T}; control::StepController
    jacobian::J; system::Matrix{Float64}; pivots::Vector{Int}
end
const d_ = 1 / (2 + sqrt(2)); const e32 = 6 + sqrt(2)
R._control_constants(::Type{ROS23}) = (order = 3, pi_error = 0.7 / 3, pi_memory = 0.4 / 3, strongest_from = typemax(Int))
function bind_stepper(a::ROS23, d::Deployment, e::Executor{T}) where {T}
    b() = zero(e.xbuf); n = length(e.xbuf); J = StateJacobian(d, e)
    R23{T,typeof(J)}(b(), b(), b(), b(), (b(), b(), b()), b(), StepController(a.reltol, a.abstol, Inf, 0.0), J, zeros(n, n), zeros(Int, n))
end
start_point(s::R23) = (s.x₀, s.ẋ₀)
function attempt!(s::R23, model::Model, h)
    e = model.executor; x, ẋ = e.xbuf, e.ẋbuf; t = e.clock.t; hs = R._seconds(h)
    (; x₀, ẋ₀, ẋₜ, F₁, k, xnext, jacobian, system, pivots) = s; (k₁, k₂, k₃) = k
    copyto!(x₀, x); evaluate!(model); copyto!(ẋ₀, ẋ)
    state_jacobian!(jacobian, e)
    ts = R._seconds(t); δ = ts + min(hs, sqrt(hs * eps(max(abs(ts), hs)))) - ts
    if δ > 0; e.clock.t = t + δ; evaluate!(model); ẋₜ .= (ẋ .- ẋ₀) ./ δ; else; fill!(ẋₜ, 0); end
    _factorize!(_system!(system, jacobian.matrix, 1 / (hs * d_)), pivots) > 0 && return (xnext .= NaN; R._decide!(s, hs, Inf, e.cursor.attempt))
    g = 1 / (hs * d_)
    @inbounds for i in eachindex(x); k₁[i] = g * (ẋ₀[i] + h * d_ * ẋₜ[i]); end; _solve!(k₁, system, pivots)
    @inbounds for i in eachindex(x); x[i] = x₀[i] + h / 2 * k₁[i]; end
    e.clock.t = t + h / 2; evaluate!(model); copyto!(F₁, ẋ)
    @inbounds for i in eachindex(x); k₂[i] = g * (F₁[i] - k₁[i]); end; _solve!(k₂, system, pivots)
    @inbounds for i in eachindex(x); k₂[i] += k₁[i]; xnext[i] = x₀[i] + h * k₂[i]; end
    copyto!(x, xnext); e.clock.t = t + h; evaluate!(model)
    @inbounds for i in eachindex(x); k₃[i] = g * (ẋ[i] - e32 * (k₂[i] - F₁[i]) - 2 * (k₁[i] - ẋ₀[i]) + h * d_ * ẋₜ[i]); end; _solve!(k₃, system, pivots)
    err = 0.0; v = R._seconds
    @inbounds for i in eachindex(x)
        sc = s.control.abstol + s.control.reltol * max(abs(v(x₀[i])), abs(v(xnext[i])))
        err = max(err, abs(hs / 6 * (v(k₁[i]) - 2v(k₂[i]) + v(k₃[i]))) / sc)
        isfinite(v(xnext[i])) || (err = Inf)
    end
    R._decide!(s, hs, err, e.cursor.attempt)
end
attempts(m) = m.stepper isa Wrapped ? m.stepper.attempts : -1
fly!(m, t_end) = (while R._seconds(m.executor.clock.t) < t_end - 1e-9; step!(m; land_at = t_end); end; m)
