# The prototype: the method of MATLAB's `ode23s` as a backend of Redstone's
# stepper seam, with no edit to the package. Every probe here includes it.
#
# Two shapes are forced by the seam as it stands at 3ade9c64. The second executor
# (`Twin`) is compiled at the first attempt, since `bind_stepper` cannot reach the
# build, and so it sits in an untyped field, which allocates.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Printf
const R = Redstone
import Redstone: AbstractAlgorithm, AbstractStepper, AbstractComponent, Model, Simulation, BS3, RK4, Heun,
    bind_stepper, propose, proposes, attempt!, startpoint, checkpoint_stepper, restore_stepper!,
    reset_stepper!, discontinuity!, dense!, evaluate!, activation, compile, gather_cell, scatter_cell!,
    x_init, s_init, m_init, u_types, y_types, y_state, y_feedthrough, x_deriv, s_update, state_events,
    StateEvent, Group, Pinned, init!, run!, state, frame!, checkpoint, restore!, linearize, taps,
    get_state, set, build, Deployment, NoHooks
import Redstone.Library: Freeze, Source

struct JacTag end

struct ROS23 <: AbstractAlgorithm
    reltol::Float64; abstol::Float64
    fixed::Bool        # propose nothing, always accept
    dfdt::Bool         # finite-difference ∂f/∂t
    hermite::Bool      # the seam's default interpolant in place of the method's own
    start::Bool        # BS3's starting bound
end
ROS23(; reltol = 1e-3, abstol = 1e-6, fixed = false, dfdt = true, hermite = false, start = true) =
    ROS23(reltol, abstol, fixed, dfdt, hermite, start)
proposes(a::ROS23) = !a.fixed

# The Dual twin: an executor at the Jacobian's scalar and what it copies from the nominal one.
struct Twin{W,E,C,M}
    exec::E; cells::C; modes::M
end
function Twin(model::Model{T}, ::Val{W}) where {T,W}
    D = ForwardDiff.Dual{JacTag,T,W}
    b, e = model.deployment.build, model.exec
    act = activation(b, D)
    twin = compile(b, act, model.deployment.schedule; chunk_size = e.chunk_size, algorithm = RK4())
    cells = Any[]
    for f in b.structure.root_inputs
        push!(cells, act.layout.addr[("", f)] => e.act.layout.addr[("", f)])
    end
    for (ci, c) in enumerate(b.structure.components)
        R._frozen(c.tier, D) || continue
        for n in R._ports(b.outputs.components[ci])
            push!(cells, act.layout.addr[(c.path, n)] => e.act.layout.addr[(c.path, n)])
        end
    end
    modes = Any[twin.mstores[i] => e.mstores[i] for i in eachindex(e.mstores) if e.mstores[i] !== nothing]
    c, m = Tuple(cells), Tuple(modes)
    Twin{W,typeof(twin),typeof(c),typeof(m)}(twin, c, m)
end
@inline _copycells(::Tuple{}, a, b) = nothing
@inline _copycells(c::Tuple, a, b) = (p = first(c); scatter_cell!(a, p.first, gather_cell(b, p.second)); _copycells(Base.tail(c), a, b))
@inline _copymodes(::Tuple{}) = nothing
@inline _copymodes(m::Tuple) = (p = first(m); p.first[] = p.second[]; _copymodes(Base.tail(m)))

# J ← ∂ẋ/∂x at the nominal executor's clock, inputs, held outputs and modes, at x
function jacobian!(J, tw::Twin{W}, e, x) where {W}
    d = tw.exec; n = length(x); DT = eltype(d.xbuf)
    _copycells(tw.cells, d.table, e.table); _copymodes(tw.modes)
    d.clock.t = DT(e.clock.t)
    for lo in 1:W:n
        @inbounds for i in 1:n
            d.xbuf[i] = DT(x[i], ForwardDiff.Partials(ntuple(j -> eltype(x)(i == lo + j - 1), Val(W))))
        end
        evaluate!(d)
        @inbounds for j in 0:min(W, n - lo + 1)-1, i in 1:n
            J[i, lo+j] = ForwardDiff.partials(d.ẋbuf[i], j + 1)
        end
    end
end

function plu!(A, p)          # in place, partial pivoting, no allocation
    n = size(A, 1)
    @inbounds for k in 1:n
        m = k; for i in k+1:n; abs(A[i,k]) > abs(A[m,k]) && (m = i); end
        p[k] = m
        m != k && for j in 1:n; (A[k,j], A[m,j]) = (A[m,j], A[k,j]); end
        piv = inv(A[k,k]); for i in k+1:n; A[i,k] *= piv; end
        for j in k+1:n; a = A[k,j]; @simd for i in k+1:n; A[i,j] -= A[i,k] * a; end; end
    end
end
function psolve!(A, p, b)
    n = length(b)
    @inbounds begin
        for k in 1:n; m = p[k]; m != k && ((b[k], b[m]) = (b[m], b[k])); end
        for j in 1:n; a = b[j]; @simd for i in j+1:n; b[i] -= A[i,j] * a; end; end
        for j in n:-1:1; b[j] /= A[j,j]; a = b[j]; @simd for i in 1:j-1; b[i] -= A[i,j] * a; end; end
    end
end

mutable struct ROS23Stepper{T} <: AbstractStepper
    const alg::ROS23
    const x₀::Vector{T}; const F₀::Vector{T}; const F₁::Vector{T}; const F₂::Vector{T}
    const k₁::Vector{T}; const k₂::Vector{T}; const k₃::Vector{T}; const ft::Vector{T}
    const J::Matrix{T}; const W::Matrix{T}; const p::Vector{Int}
    proposal::Float64; memory::Float64
    twin::Any
    steps::Int; rejects::Int
end
bind_stepper(a::ROS23, ::Type{T}, n::Int) where {T} =
    ROS23Stepper{T}(a, ntuple(_ -> zeros(T, n), 8)..., zeros(T, n, n), zeros(T, n, n), zeros(Int, n), Inf, 0.0, nothing, 0, 0)
propose(s::ROS23Stepper) = s.alg.fixed ? nothing : s.proposal
checkpoint_stepper(s::ROS23Stepper) = (s.proposal, s.memory)
restore_stepper!(s::ROS23Stepper, (p, m)::Tuple{Float64,Float64}) = (s.proposal = p; s.memory = m; nothing)
reset_stepper!(s::ROS23Stepper) = (s.proposal = Inf; s.memory = 0.0; s.steps = 0; s.rejects = 0; nothing)
discontinuity!(s::ROS23Stepper) = (s.memory = 0.0; nothing)
startpoint(s::ROS23Stepper) = (s.x₀, s.F₀)

const d_ = 1 / (2 + sqrt(2)); const e32 = 6 + sqrt(2)

function attempt!(s::ROS23Stepper, model::Model, h)
    s.twin === nothing && (s.twin = Twin(model, Val(min(8, length(s.x₀)))))
    _attempt!(s, model, s.twin, h)
end
function _attempt!(s, model, twin, h)
    e = model.exec; x, ẋ, xt = e.xbuf, e.ẋbuf, e.xnext
    (; x₀, F₀, F₁, F₂, k₁, k₂, k₃, ft, J, W, p) = s
    n = length(x); t = e.clock.t
    first_try = e.cursor.attempt ≤ 1
    copyto!(x₀, x)
    evaluate!(model); copyto!(F₀, ẋ)
    if first_try                           # a retry starts from the same point, so J and ft stand
        jacobian!(J, twin, e, x₀)
        if s.alg.dfdt
            tv = R._seconds(t); δ = max(sqrt(eps()) * max(abs(tv), 1e-3), 4eps(tv)); e.clock.t = t + δ; δ = R._seconds(e.clock.t) - tv
            evaluate!(model); @inbounds for i in 1:n; ft[i] = (ẋ[i] - F₀[i]) / δ; end
        end
    end
    @inbounds for j in 1:n, i in 1:n; W[i,j] = (i == j) - h * d_ * J[i,j]; end
    plu!(W, p)
    @inbounds for i in 1:n; k₁[i] = F₀[i] + h * d_ * ft[i]; end
    psolve!(W, p, k₁)
    @inbounds for i in 1:n; x[i] = x₀[i] + h / 2 * k₁[i]; end
    e.clock.t = t + h / 2; evaluate!(model); copyto!(F₁, ẋ)
    @inbounds for i in 1:n; k₂[i] = F₁[i] - k₁[i]; end
    psolve!(W, p, k₂)
    @inbounds for i in 1:n; k₂[i] += k₁[i]; xt[i] = x₀[i] + h * k₂[i]; end
    s.steps += 1
    s.alg.fixed && return true
    copyto!(x, xt); e.clock.t = t + h; evaluate!(model); copyto!(F₂, ẋ)
    @inbounds for i in 1:n; k₃[i] = F₂[i] - e32 * (k₂[i] - F₁[i]) - 2 * (k₁[i] - F₀[i]) + h * d_ * ft[i]; end
    psolve!(W, p, k₃)
    v = R._seconds; hv = v(h); err = 0.0          # the values alone, as BS3
    @inbounds for i in 1:n
        sc = s.alg.abstol + s.alg.reltol * max(abs(v(x₀[i])), abs(v(xt[i])))
        err = max(err, abs(hv / 6 * (v(k₁[i]) - 2v(k₂[i]) + v(k₃[i]))) / sc)
        isfinite(v(xt[i])) || (err = Inf)
    end
    if !(err ≤ 1)                          # BS3's controller, unchanged
        s.rejects += 1
        starting = s.proposal == Inf
        s.proposal = hv * (isfinite(err) ? max(R.BS3_STRONGEST, R.BS3_SAFETY / cbrt(err)) : R.BS3_STRONGEST)
        if starting && s.alg.start                # BS3's starting bound
            rate = maximum(abs(v(F₀[i])) / max(abs(v(x₀[i])), s.alg.abstol / s.alg.reltol) for i in 1:n) /
                   (R.BS3_START_FRACTION * cbrt(s.alg.reltol))
            rate > 0 && (s.proposal = min(s.proposal, 1 / rate))
        end
        return false
    end
    f = s.memory == 0.0 ? R.BS3_SAFETY / cbrt(err) : R.BS3_SAFETY * err^-R.BS3_PI_ERROR * s.memory^R.BS3_PI_MEMORY
    s.proposal = hv * clamp(f, R.BS3_SHRINK, R.BS3_GROWTH); s.memory = max(err, R.BS3_MEMORY_FLOOR)
    true
end
function dense!(s::ROS23Stepper, x̂, x₁, ẋ₁, θ::Float64, h)
    s.alg.hermite && return invoke(dense!, Tuple{AbstractStepper,Any,Any,Any,Float64,Any}, s, x̂, x₁, ẋ₁, θ, h)
    a = θ * (1 - θ) / (1 - 2d_); b = θ * (θ - 2d_) / (1 - 2d_)
    @inbounds for i in eachindex(x̂); x̂[i] = s.x₀[i] + h * (a * s.k₁[i] + b * s.k₂[i]); end
end
