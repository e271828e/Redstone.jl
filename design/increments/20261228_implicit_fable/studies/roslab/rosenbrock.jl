# A small laboratory for Rosenbrock and W methods. Plain Julia, no framework.
module Ros
using LinearAlgebra, ForwardDiff
import OrdinaryDiffEqRosenbrock as R
const RT = R.OrdinaryDiffEqRosenbrockTableaus

"""
A tableau in the transformed form
`(I/(hγ) - J) U_i = f(t + c_i h, x + Σ A_ij U_j) + Σ C_ij U_j / h + h d_i f_t`,
`x1 = x + Σ b_i U_i`, `err = Σ e_i U_i`. `p` is the order of the solution, `k` the
exponent of the error estimate, `same[i]` the earlier stage whose evaluation stage `i` repeats.
"""
struct Tab
    name::String
    A::Matrix{Float64}; C::Matrix{Float64}; γ::Float64
    c::Vector{Float64}; d::Vector{Float64}
    b::Vector{Float64}; e::Vector{Float64}
    p::Int; k::Int; w::Bool
    H::Union{Nothing,Matrix{Float64}}      # Rodas-type dense rows
    dense::Union{Nothing,Function}         # θ -> weights on U
    same::Vector{Int}
    fresh::Int                             # evaluations per attempt, the first included
end
nstages(T::Tab) = length(T.b)

function Tab(name, A, C, γ, c, d, b, e, p, k, w, H; dense=nothing)
    s = length(b)
    same = zeros(Int, s)
    for i in 2:s, j in 1:i-1
        if same[i] == 0 && abs(c[i] - c[j]) < 1e-12 && all(l -> A[i,l] == (l < j ? A[j,l] : 0.0), 1:i-1)
            same[i] = same[j] == 0 ? j : same[j]
        end
    end
    if H !== nothing && dense === nothing
        dense = θ -> begin
            w = θ .* b
            acc = zeros(s)
            for r in size(H, 1):-1:1
                acc = H[r, :] .+ θ .* acc
            end
            w .+ θ * (1 - θ) .* acc
        end
    end
    Tab(name, A, C, γ, c, d, b, e, p, k, w, H, dense, same, count(==(0), same))
end

"Transform the classic form: `α`, `Γ` with its diagonal, `b`, `e`."
function classic(name, α, Γ, b, e, p, k, w; dense=nothing)
    Γi = inv(LowerTriangular(Γ))
    A = α * Γi
    C = Matrix(Diagonal(1 ./ diag(Γ))) - Matrix(Γi)
    s = length(b)
    for i in 1:s, j in i:s; A[i,j] = 0; C[i,j] = 0; end
    dn = dense === nothing ? nothing : θ -> vec(dense(θ)' * Γi)
    Tab(name, Matrix(A), C, Γ[1,1], vec(sum(α, dims=2)), vec(sum(Γ, dims=2)), vec(b' * Γi), vec(e' * Γi), p, k, w, nothing; dense=dn)
end

function ode23s()
    d = 1 / (2 + sqrt(2)); e32 = 6 + sqrt(2)
    α = [0 0 0; .5 0 0; 0 1 0]
    Γ = [d 0 0; -d d 0; d*(e32-2) -d*e32 d]
    classic("ode23s", float.(α), Γ, [0., 1, 0], [1/6, -1/3, 1/6], 2, 3, true;
            dense = θ -> [θ*(1-θ)/(1-2d), θ*(θ-2d)/(1-2d), 0.0])
end
"ROS2 with the small γ. Any γ is a W method of order 2; `e` compares with the first-order solution."
function ros2(γ, name)
    α = [0. 0; 1 0]; Γ = [γ 0; -2γ γ]
    classic(name, α, Γ, [.5, .5], [-.5, .5], 2, 2, true)
end
function pkg(name, tabf, p, k, w; rows=0)
    t = tabf(Float64, Float64)
    H = size(t.H, 1) == 0 ? nothing : t.H[1:(rows == 0 ? size(t.H,1) : rows), :]
    sq(M) = (S = zeros(length(t.b), length(t.b)); S[1:size(M,1), 1:size(M,2)] = M; S)
    Tab(name, sq(t.A), sq(t.C), t.gamma, copy(t.c), copy(t.d), copy(t.b), copy(t.btilde), p, k, w, H)
end

const METHODS = Tab[
    ode23s(),
    ros2(1 - 1/sqrt(2), "ROS2"),
    pkg("ROS2S", RT.ROS2SRodasTableau, 2, 2, true),
    pkg("ROS2PR", RT.ROS2PRRodasTableau, 2, 2, false),
    pkg("Rodas23W", R.Rodas23WRodasTableau, 2, 3, true; rows=1),
    pkg("ROS3P", RT.ROS3PRodasTableau, 3, 3, false),
    pkg("Rodas3", RT.Rodas3RodasTableau, 3, 3, false),
    pkg("Rodas3P", RT.Rodas3PRodasTableau, 3, 3, false; rows=2),
    pkg("ROS34PW1a", RT.ROS34PW1aRodasTableau, 3, 3, true),
    pkg("ROS34PW2", RT.ROS34PW2RodasTableau, 3, 3, true),
    pkg("ROS34PRw", RT.ROS34PRwRodasTableau, 3, 3, true),
    pkg("ROS3PRL2", RT.ROS3PRL2RodasTableau, 3, 3, false),
    pkg("ROS34PW3", R.ROS34PW3RodasTableau, 4, 3, true),
    pkg("Rodas4", RT.Rodas4Tableau, 4, 4, false),
    pkg("Rodas4P", RT.Rodas4PTableau, 4, 4, false),
    pkg("Rodas4P2", RT.Rodas4P2Tableau, 4, 4, false),
    pkg("Rodas4PW", RT.Rodas4PWTableau, 4, 4, true),
    pkg("Rodas5P", R.Rodas5PTableau, 5, 5, false),
]
tab(name) = METHODS[findfirst(t -> t.name == name, METHODS)]

"R(z) of the solution weights `w`, and at infinity through a large z."
function stability(T::Tab, z; w=T.b)
    s = nstages(T); U = zeros(ComplexF64, s)
    for i in 1:s
        g = 1.0 + 0im; r = 0.0im
        for j in 1:i-1; g += T.A[i,j]*U[j]; r += T.C[i,j]*U[j]; end
        U[i] = (z*g + r) / (1/T.γ - z)
    end
    1 + sum(w .* U)
end

# ------------------------------------------------------------------ problems

"""
`f!(dx, x, u, t)`; `tick!(u, x, t, k)` runs at `k*period`; `period = 0` for none.
`x0`, `u0` starts; `samples` the instants of the error measure.
"""
Base.@kwdef struct Prob
    name::String
    f!::Function
    x0::Vector{Float64}
    u0::Vector{Float64} = Float64[]
    tick!::Function = (u, x, t, k) -> nothing
    period::Float64 = 0.0
    tend::Float64
    t0::Float64 = 0.0                       # the clock at the start; `f!` and `tick!` read the absolute clock
    logsamples::Bool = false
    scale::Vector{Float64} = ones(length(x0))
    rule::Union{Nothing,Function} = nothing            # the increment from `x_j`, in place of `scale`
    soft::Vector{Tuple{Int,Int}} = Tuple{Int,Int}[]    # a hole in a coupling that is not stiff
    couple::Vector{Tuple{Int,Int}} = Tuple{Int,Int}[]  # a hole in what drives the fast states, or what they drive
    stiff::Vector{Tuple{Int,Int}} = Tuple{Int,Int}[]   # a hole in the stiff part
    timedep::Bool = false                              # explicit time dependence between ticks
    fast::Vector{Int} = Int[]                          # the fast states
    note::String = ""
end
nticks(P::Prob) = P.period == 0 ? 0 : round(Int, P.tend / P.period)
samples(P::Prob) = P.logsamples ? exp10.(range(log10(P.tend) - 9, log10(P.tend), 200)) :
                   collect(range(P.tend / 200, P.tend, 200))

function jac_exact!(J, P::Prob, x, u, t)
    dx = similar(x)
    ForwardDiff.jacobian!(J, (d, y) -> P.f!(d, y, u, t), dx, x)
    J
end
increment(P::Prob, x, j) = P.rule === nothing ? sqrt(eps()) * max(abs(x[j]), P.scale[j]) : P.rule(x[j])
"`guard` retries a column backward where the forward evaluation throws or is not finite."
function jac_fd!(J, P::Prob, x, u, t, f0; guard=false, st=nothing)
    y = copy(x); d = similar(x)
    if guard
        safe!(d, y) = try P.f!(d, y, u, t); all(isfinite, d) catch e; e isa DomainError || rethrow(); false end
        for j in eachindex(x)
            s = increment(P, x, j)
            y[j] = x[j] + s
            if !safe!(d, y); y[j] = x[j] - s; st.nf += 1; safe!(d, y) || fill!(d, NaN); end
            δ = y[j] - x[j]; @. J[:, j] = (d - f0) / δ; y[j] = x[j]
        end
        return J
    end
    for j in eachindex(x)
        δ = increment(P, x, j)
        y[j] = x[j] + δ; δ = y[j] - x[j]
        P.f!(d, y, u, t)
        @. J[:, j] = (d - f0) / δ
        y[j] = x[j]
    end
    J
end
"""
Forward differences that test a large entry for a jump. Where `δ_j` moves `h f_i` by more than 1 % of the
tolerance, the column is taken again over `4δ_j`; an entry that falls to under a half is a jump and becomes zero.
"""
function jac_fdjump!(J, P::Prob, x, u, t, f0, h, rt, at, st)
    y = copy(x); d = similar(x); d2 = similar(x)
    for j in eachindex(x)
        s = increment(P, x, j)
        y[j] = x[j] + s; δ = y[j] - x[j]; P.f!(d, y, u, t)
        if any(i -> h * abs(d[i] - f0[i]) > 0.01 * (at + rt * abs(x[i])), eachindex(x))
            y[j] = x[j] + 4s; δ2 = y[j] - x[j]; P.f!(d2, y, u, t); st.nf += 1
            for i in eachindex(x)
                a = (d[i] - f0[i]) / δ; b = (d2[i] - f0[i]) / δ2
                J[i, j] = h * abs(d[i] - f0[i]) > 0.01 * (at + rt * abs(x[i])) && abs(b) < 0.5abs(a) ? 0.0 : a
            end
        else
            @. J[:, j] = (d - f0) / δ
        end
        y[j] = x[j]
    end
    J
end
ft_exact(P::Prob, x, u, t) = ForwardDiff.derivative(s -> (d = Vector{typeof(s)}(undef, length(x)); P.f!(d, x, u, s); d), t)

# ------------------------------------------------------------------ integrator

Base.@kwdef mutable struct Stats
    acc::Int = 0; rej::Int = 0; nf::Int = 0; njac::Int = 0; nfact::Int = 0; nsolve::Int = 0
    hsame_bits::Int = 0; hsame::Int = 0; attempts::Int = 0; status::Symbol = :ok
    floor_rej::Int = 0       # steps accepted at the floor after a rejection there
    floor_budget::Int = 0    # steps sent to the floor by the spent budget
    rejtick::Int = 0         # rejections on the first attempt group after a tick
end
struct Rec
    t::Float64; h::Float64; x0::Vector{Float64}; f0::Vector{Float64}
    x1::Vector{Float64}; U::Vector{Vector{Float64}}; u::Vector{Float64}; first::Bool; err::Float64
end

errnorm(e, x0, x1, rt, at) = (m = 0.0; for i in eachindex(e)
        isfinite(x1[i]) && isfinite(e[i]) || return Inf
        m = max(m, abs(e[i]) / (at + rt * max(abs(x0[i]), abs(x1[i])))) end; m)

"One attempt from `(t, x, f0)`. Fills `U`, returns `x1`, `e`."
function attempt!(U, x1, e, T::Tab, P::Prob, F, h, t, x, u, f0, dT, st)
    s = nstages(T); n = length(x)
    fs = Vector{Vector{Float64}}(undef, s); fs[1] = f0
    y = similar(x); r = similar(x)
    for i in 1:s
        if i > 1
            if T.same[i] != 0
                fs[i] = fs[T.same[i]]
            else
                copyto!(y, x)
                for j in 1:i-1; a = T.A[i,j]; a == 0 || (@. y += a * U[j]); end
                fs[i] = similar(x); P.f!(fs[i], y, u, t + T.c[i]*h); st.nf += 1
            end
        end
        copyto!(r, fs[i])
        for j in 1:i-1; c = T.C[i,j] / h; c == 0 || (@. r += c * U[j]); end
        dT === nothing || (@. r += h * T.d[i] * dT)
        ldiv!(U[i], F, r); st.nsolve += 1
    end
    copyto!(x1, x); fill!(e, 0)
    for i in 1:s
        T.b[i] == 0 || (@. x1 += T.b[i] * U[i])
        T.e[i] == 0 || (@. e += T.e[i] * U[i])
    end
end

function hstart(P, k, x, u, t, f0, rt, at, reach, st)
    rate = slope = 0.0
    for i in eachindex(x)
        rate = max(rate, abs(f0[i]) / max(abs(x[i]), at/rt)); slope = max(slope, abs(f0[i]) / (at + rt*abs(x[i])))
    end
    rate == 0 && return reach
    probe = min(0.01 / rate, reach)
    y = x .+ probe .* f0; d = similar(x); P.f!(d, y, u, t + probe); st.nf += 1
    for i in eachindex(x); slope = max(slope, abs(d[i]-f0[i]) / probe / (at + rt*abs(x[i]))); end
    min(1 / rate, (0.01 / slope)^(1/k), reach)
end

"""
Integrate. `jac` is `:exact`, `:fd`, or a vector of `(i, j)` entries zeroed in the exact one.
`age` is the number of steps a Jacobian serves; a rejection on a stale one refreshes it.
`ctrl` is `:PI`, `:I`, `:G` (Gustafsson), `:PKG` (OrdinaryDiffEq's) or `(α·k, β·k)`.
`tickstart` is what a tick does to the proposal: `:keep`, `:hairer` a new first-step estimate,
`:kick` that estimate where the derivative jumped, `:onreject` that estimate at the first rejection.
`rfloor` is the strongest shrink of a rejection.
"""
function solve(P::Prob, T::Tab; rt=1e-3, at=1e-6, jac=:exact, ft=:exact, ctrl=:PI, age=1,
               h0=0.0, record=false, fixed=0.0, maxatt=2_000_000, hmin=1e-14, keepJ=true, refactor=false,
               jactick=false, nogrow=false, tickstart=:keep, rfloor=0.2,
               rej2=1.0, hfloor=0.0, hmax=Inf, budget=typemax(Int))
    n = length(P.x0); s = nstages(T); st = Stats(); k = T.k
    x = copy(P.x0); u = copy(P.u0); t = P.t0; tstop = P.t0 + P.tend
    ts = [t]; xs = [copy(x)]; us = [copy(u)]; recs = Rec[]
    f0 = similar(x); x1 = similar(x); e = similar(x); U = [similar(x) for _ in 1:s]
    J = zeros(n, n); W = zeros(n, n); F = nothing; hF = NaN; hlast = NaN
    jage = typemax(Int); prop = 0.0; mem = 0.0; hacc = 0.0; eacc = 0.0
    nt = nticks(P); kt = 0; started = false
    αk, βk = ctrl isa Tuple ? ctrl : (0.7, 0.4)
    while t < tstop
        tlim = tstop
        fresh_tick = false
        if nt > 0
            P.tick!(u, x, t, kt); kt += 1; us[end] = copy(u)
            tlim = P.t0 + kt * P.period; mem = 0.0; hacc = 0.0; fresh_tick = true
            jactick && (jage = typemax(Int))
        end
        while t < tlim
            P.f!(f0, x, u, t); st.nf += 1
            if !started
                prop = fixed > 0 ? fixed : h0 > 0 ? h0 : hstart(P, k, x, u, t, f0, rt, at, tlim - t, st); started = true
            end
            if fresh_tick && fixed == 0 && kt > 1 && tickstart in (:hairer, :kick)
                go = tickstart === :hairer
                if tickstart === :kick           # the jump of the derivative, for one more evaluation
                    P.f!(x1, x, us[end-1], t); st.nf += 1
                    go = any(i -> abs(f0[i] - x1[i]) * min(prop, tlim - t) > at + rt*abs(x[i]), eachindex(x))
                end
                go && (prop = min(prop, hstart(P, k, x, u, t, f0, rt, at, tlim - t, st)))
            end
            newJ = jage >= age
            dT = ft === :exact ? ft_exact(P, x, u, t) : nothing; δlast = NaN; natt = 0; tofloor = false
            rejected = false; again = false
            while true
                rem = tlim - t
                if fixed > 0
                    h = fixed; last = rem <= h * (1 + 1e-9)
                    last && (h = rem)
                else
                    cap = tofloor ? hfloor : clamp(prop, hfloor, hmax)
                    Nf = hfloor > 0 ? max(1.0, floor(rem * (1 + 1e-12) / hfloor)) : Inf      # no step shorter than rem / Nf
                    N = cap >= rem ? 1.0 : max(1.0, min(ceil((rem - 1e-12*rem) / cap), Nf))
                    h = rem / N; last = N == 1.0
                end
                if newJ
                    if jac === :exact; jac_exact!(J, P, x, u, t)
                    elseif jac === :fd; jac_fd!(J, P, x, u, t, f0)
                    elseif jac === :fdguard; jac_fd!(J, P, x, u, t, f0; guard=true, st)
                    elseif jac === :fdjump; jac_fdjump!(J, P, x, u, t, f0, h, rt, at, st)
                    elseif jac === :zero; fill!(J, 0)
                    elseif jac isa Function; jac_exact!(J, P, x, u, t); jac(J)
                    else jac_exact!(J, P, x, u, t); for (i, j) in jac; J[i, j] = 0; end
                    end
                    st.njac += 1; jage = 0; newJ = false; hF = NaN
                end
                st.attempts += 1
                h == hlast && (st.hsame_bits += 1)
                abs(h - hlast) <= 1e-9 * h && (st.hsame += 1)
                hlast = h
                if !(abs(h - hF) <= 1e-9 * h)
                    @. W = -J
                    for i in 1:n; W[i,i] += 1 / (h * T.γ); end
                    if !all(isfinite, W); st.status = :nonfinite; break; end
                    F = lu!(W; check=false); st.nfact += 1; hF = h
                end
                if ft isa Function              # one forward difference of length `ft(t, h)`, taken again where it changes
                    δ = ft(t, h); δ = (t + δ) - t
                    if δ != δlast
                        dT = similar(x)
                        if δ > 0; P.f!(dT, x, u, t + δ); st.nf += 1; @. dT = (dT - f0) / δ else fill!(dT, 0) end
                        δlast = δ
                    end
                end
                ok = issuccess(F); natt += 1
                err = Inf
                if ok
                    attempt!(U, x1, e, T, P, F, h, t, x, u, f0, dT, st)
                    err = errnorm(e, x, x1, rt, at)
                end
                atfloor = hfloor > 0 && fixed == 0 && err > 1 && h <= rem / Nf * (1 + 1e-12)
                if atfloor
                    tofloor || (st.floor_rej += 1)
                    if !all(isfinite, x1); st.status = :nonfinite; break; end
                end
                if fixed > 0 || err <= 1 || atfloor
                    st.acc += 1; jage += 1
                    record && push!(recs, Rec(t, h, copy(x), copy(f0), copy(x1), [copy(v) for v in U], copy(u), fresh_tick, err))
                    fresh_tick = false
                    st.attempts > maxatt && (st.status = :maxsteps)
                    !last && t + h == t && (st.status = :floor)
                    t = last ? tlim : t + h; copyto!(x, x1)
                    push!(ts, t); push!(xs, copy(x)); push!(us, copy(u))
                    if atfloor
                        prop = h * (isfinite(err) ? max(rfloor, 0.9 * err^(-1/k)) : rfloor)
                    elseif fixed == 0
                        elem = 0.9 * err^(-1/k)
                        fac = if ctrl === :I; elem
                        elseif ctrl === :G
                            hacc == 0 ? elem : min(elem, 0.9 * (h / hacc) * (max(eacc, 1e-2) / err^2)^(1/k))
                        elseif ctrl === :PKG
                            q = clamp(err^(0.7/T.p) * (mem == 0 ? 1e-4 : mem)^(-0.4/T.p) / 0.9, 0.1, 5.0)
                            1 <= q <= 1.2 ? 1.0 : 1 / q
                        else mem == 0 ? elem : 0.9 * err^(-αk/k) * mem^(βk/k) end
                        cap = nogrow && rejected ? 1.0 : 10.0
                        prop = h * clamp(fac, 0.2, cap); mem = max(err, 1e-4); hacc = h; eacc = err
                    end
                    break
                end
                st.rej += 1; rejected = true; fresh_tick && (st.rejtick += 1)
                prop = h * (isfinite(err) ? max(rfloor, 0.9 * err^(ctrl === :PKG ? -0.7/T.p : -1/k)) : rfloor)
                natt >= 2 && (prop = min(prop, rej2 * h))      # from the second rejection of one step on
                tickstart === :onreject && fresh_tick && !again &&
                    (prop = min(prop, hstart(P, k, x, u, t, f0, rt, at, tlim - t, st)); again = true)
                (jage > 0 || !keepJ) && (newJ = true)
                natt == budget && (tofloor = true; st.floor_budget += 1)
                if h < hmin * max(1.0, t - P.t0) || st.attempts > maxatt
                    st.status = st.attempts > maxatt ? :maxsteps : :floor; break
                end
            end
            st.status === :ok || return (; st, ts, xs, us, recs)
        end
        st.status === :ok || break
    end
    all(isfinite, x) || (st.status = :nonfinite)
    (; st, ts, xs, us, recs)
end

# ------------------------------------------------------------------ reference and error

struct Ref; P::Prob; ts::Vector{Float64}; xs::Vector{Vector{Float64}}; us::Vector{Vector{Float64}}; end
function reference(P::Prob; rt=1e-11, at=1e-12)
    r = solve(P, tab("Rodas5P"); rt, at, maxatt=5_000_000)
    r.st.status === :ok || error("reference failed on $(P.name): $(r.st.status)")
    Ref(P, r.ts, r.xs, r.us)
end
"The reference at `t`, by one Rodas5P step from the last stored point."
function (R::Ref)(t)
    i = searchsortedlast(R.ts, t); i = clamp(i, 1, length(R.ts))
    h = t - R.ts[i]; h <= 1e-15 * max(1, t) && return R.xs[i]
    step_to(R.P, R.ts[i], R.xs[i], R.us[i], h, 1)
end
"`N` Rodas5P steps over `h`."
function step_to(P, t, x, u, h, N; T=tab("Rodas5P"))
    st = Stats(); n = length(x); x = copy(x)
    U = [similar(x) for _ in 1:nstages(T)]; e = similar(x); J = zeros(n, n); f0 = similar(x); x1 = similar(x)
    hh = h / N
    for m in 1:N
        P.f!(f0, x, u, t); jac_exact!(J, P, x, u, t)
        F = lu!(Matrix(I/(hh*T.γ) - J)); attempt!(U, x1, e, T, P, F, hh, t, x, u, f0, ft_exact(P, x, u, t), st)
        copyto!(x, x1); t += hh
    end
    x
end
"Max over the samples, at the first step end past each, and over the states."
function achieved(r, R::Ref, rt, at)
    m = 0.0; lasti = 0; tw = 0.0
    for s in samples(R.P)
        i = searchsortedfirst(r.ts, r.ts[1] + s * (1 - 1e-12)); i = min(i, length(r.ts)); i == lasti && continue; lasti = i
        xr = R(r.ts[i] - r.ts[1])
        for j in eachindex(xr)
            v = abs(r.xs[i][j] - xr[j]) / (at + rt * abs(xr[j])); (v > m || isnan(v)) && (m = v; tw = r.ts[i])
        end
    end
    m
end
end # module
