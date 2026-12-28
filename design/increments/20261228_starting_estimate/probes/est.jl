using Redstone, StaticArrays, Printf
import Redstone: AbstractComponent, x_init, y_types, y_state, x_deriv, Group, Model, BS3, DP5,
    init!, step!, evaluate!, propose, restore_stepper!, attempt!, start_point, StepHooks,
    step_start!, settled!, StepError, NonfiniteState

# --- a component over any flow f(x, t), which counts its evaluations and its reach
mutable struct Probe; n::Int; reach::Float64; t::Float64; on::Bool; end
const P = Probe(0, 0.0, 0.0, false)
struct ODE{F,N} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
x_init(c::ODE) = c.x0
y_types(::ODE{F,N}) where {F,N} = SVector{N,Float64}
y_state(::ODE, (; x)) = x
function x_deriv(c::ODE, (; x, t))
    if P.on
        P.n += 1; P.reach = max(P.reach, maximum(abs, x)); P.t = max(P.t, t)
    end
    c.f(x, t)
end

# --- candidates: each returns (h, evaluations) and leaves state, clock and table to the next sweep
order(::BS3) = 3; order(::DP5) = 5
struct Ctx; x; f0; sc; tolsc; t; rel; abs; p; bound; model; end
function ctx(model, alg, bound)
    e = model.exec; evaluate!(e)
    x = copy(e.xbuf); f0 = copy(e.ẋbuf)
    Ctx(x, f0, max.(abs.(x), alg.abstol/alg.reltol), alg.abstol .+ alg.reltol .* abs.(x),
        e.clock.t, alg.reltol, alg.abstol, order(alg), bound, model)
end
function euler(c::Ctx, h)
    e = c.model.exec
    e.xbuf .= c.x .+ h .* c.f0; e.clock.t = c.t + h
    evaluate!(e); f1 = copy(e.ẋbuf)
    e.xbuf .= c.x; e.clock.t = c.t
    f1
end
nrm(v, s) = maximum(abs.(v) ./ s)

current(c) = (Inf, 0)
ode23(c) = (r = nrm(c.f0, c.sc) / (0.8c.rel^(1/c.p)); (r > 0 ? 1/r : Inf, 1))
function hairer(c)
    d0, d1 = nrm(c.x, c.tolsc), nrm(c.f0, c.tolsc)
    h0 = min((d0 < 1e-5 || d1 < 1e-5) ? 1e-6 : 0.01d0/d1, c.bound)
    f1 = euler(c, h0); d2 = nrm(f1 .- c.f0, c.tolsc)/h0
    m = max(d1, d2)
    h1 = m ≤ 1e-15 ? max(1e-6, 1e-3h0) : (0.01/m)^(1/c.p)
    (min(100h0, h1), 2)
end
# CVODE's CVHin, distance = the bound
function cvode(c)
    ub = 1/max(nrm(c.f0, 0.1 .* abs.(c.x) .+ c.abs), 1/(0.1c.bound)); lb = 100eps(max(abs(c.t), c.bound))
    ub < lb && return (sqrt(ub*lb), 1)
    hg = sqrt(lb*ub); n = 1; hnew = hg
    for k in 1:4
        ydd = nrm(euler(c, hg) .- c.f0, c.tolsc)/hg; n += 1
        hnew = ydd*ub^2 > 2 ? sqrt(2/ydd) : sqrt(hg*ub)
        (k == 4 || 0.5 < hnew/hg < 2) && break
        (k > 1 && hnew/hg > 2) && (hnew = hg; break)
        hg = hnew
    end
    (clamp(0.5hnew, lb, ub), n)
end
# Hairer's estimate without its two fixed times. The probe moves no state by more than 1% of
# its scale and no time by more than 1% of the bound; with nothing to go by there is no estimate.
function adapted(c)
    r = nrm(c.f0, c.sc)
    h0 = min(0.01/r, 0.01c.bound)
    f1 = euler(c, h0)
    m = max(nrm(c.f0, c.tolsc), nrm(f1 .- c.f0, c.tolsc)/h0)
    (min(1/r, (0.01/m)^(1/c.p)), 2)
end
const CAND = (; current, ode23, hairer, cvode, adapted)

# --- what a run spends
struct Stop <: StepHooks; end
step_start!(::Stop) = false; settled!(::Stop) = false
function ideal(f, x0, alg, bound)          # the longest first step that passes the error test
    m = Model(Group((; c = ODE(f, x0))); h_max = bound, h_min = 1//2^50, algorithm = alg)
    ok(h) = (init!(m); restore_stepper!(m.stepper, (1.0, 0.0));
             r = try attempt!(m.stepper, m, h) catch; false end; m.exec.xbuf .= x0; r)
    h = Float64(bound); while !ok(h) && h > 1e-12; h /= 1.1; end; h
end
function trial(f, x0, alg, bound, horizon, cand)
    m = Model(Group((; c = ODE(f, x0))); h_max = bound, h_min = 1//2^50, algorithm = alg)
    init!(m)
    P.n = 0; P.reach = 0.0; P.t = 0.0; P.on = true
    try
        h, _ = cand(ctx(m, alg, min(Float64(bound), horizon)))
        isfinite(h) ? restore_stepper!(m.stepper, (h, 0.0)) : init!(m)
        cand === current && (P.n = 0)
        cand !== current && !isfinite(h) && (P.n = 2)
        P.reach = 0.0
        step!(m; land_at = horizon); first_n = P.n; h1 = m.exec.clock.t; reach = P.reach
        steps = 1
        while m.exec.clock.t < horizon - 1e-12; step!(m; land_at = horizon); steps += 1; end
        (; h, h1, first_n, reach, steps, n = P.n, err = "")
    catch e
        c = e isa StepError ? e.cause : e
        (; h = NaN, h1 = NaN, first_n = P.n, reach = P.reach, steps = 0, n = P.n, err = string(nameof(typeof(c))))
    finally
        P.on = false
    end
end
kep(x, t) = (r3 = sqrt(x[1]^2 + x[2]^2)^3; SVector(x[3], x[4], -x[1]/r3, -x[2]/r3))
const PROBLEMS = [
 ("lag from 0, u=1",      (x,t) -> SVector(1 - x[1]),                        SVector(0.0), 5.0),
 ("oscillator (1,0)",     (x,t) -> SVector(x[2], -x[1]),                     SVector(1.0, 0.0), 10.0),
 ("Kepler e=0.8",         kep,                                               SVector(0.2, 0.0, 0.0, 3.0), 6.0),
 ("van der Pol mu=5",     (x,t) -> SVector(x[2], 5(1-x[1]^2)*x[2]-x[1]),     SVector(2.0, 0.0), 10.0),
 ("pendulum at rest",     (x,t) -> SVector(x[2], -sin(x[1])),                SVector(0.0, 0.0), 10.0),
 ("trim residual 1e-10",  (x,t) -> SVector(x[2], -9.81sin(x[1]-0.3)-x[2]+1e-10), SVector(0.3, 0.0), 10.0),
 ("rest, driven sin 3t",  (x,t) -> SVector((sin(3t) - x[1])/0.3),            SVector(0.0), 10.0),
 ("tank, sqrt outflow",   (x,t) -> SVector(0.2 - sqrt(x[1])),                SVector(1.0), 10.0),
 ("altitude 1000 + rate", (x,t) -> SVector(x[2], -9.81 - 2(x[2])),           SVector(1000.0, 0.0), 10.0),
]
