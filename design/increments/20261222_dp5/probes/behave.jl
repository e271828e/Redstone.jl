using Redstone, RedstoneExamples, StaticArrays, LinearAlgebra
import Redstone: AbstractComponent, x_init, y_types, y_state, x_deriv, m_init, state_events, StateEvent, Simulation, init!, run!, set,
  BS3, DP5, RK4, series, reads, state, get_state, status, trim!, step!
import RedstoneExamples: Longitudinal, level_flight
const N = Ref(0)
struct Kep <: AbstractComponent; e::Float64; end
x_init(c::Kep) = (r = SVector(1 - c.e, 0.0), v = SVector(0.0, sqrt((1 + c.e) / (1 - c.e))))
y_types(::Kep) = (rx = Float64,)
y_state(::Kep, (; x)) = (rx = x.r[1],)
x_deriv(::Kep, (; x)) = (N[] += 1; (r = x.v, v = -x.r / sqrt(x.r[1]^2 + x.r[2]^2)^3))
# |cos t| : reflects at q = 0, the localized event
struct Bounce <: AbstractComponent end
x_init(::Bounce) = (q = 1.0, v = 0.0)
m_init(::Bounce) = (n = 0,)
y_types(::Bounce) = (q = Float64,)
y_state(::Bounce, (; x)) = (q = x.q,)
x_deriv(::Bounce, (; x)) = (N[] += 1; (q = x.v, v = -x.q))
bguard(::Bounce, (; x)) = -x.q
bhandler(::Bounce, (; x, m)) = (x = (q = x.q, v = -x.v), m = (n = m.n + 1,))
state_events(::Bounce) = (hit = StateEvent(bguard, bhandler; localized = true),)
s2(x) = round(x; sigdigits = 3)
floors(sim) = "" 
println("== Kepler e = 0.6, 5 periods, error in r at the end; derivative blocks")
for tol in (1e-3, 1e-5, 1e-7, 1e-9), (A, n) in ((BS3, "BS3"), (DP5, "DP5"))
    sim = Simulation(Kep(0.6); h_max = 10, algorithm = A(reltol = tol, abstol = tol / 1000))
    N[] = 0; init!(sim, set()); r0 = state(sim, "").r; run!(sim; t_end = 10π)
    println(n, " ", tol, "  steps ", length(series(sim, reads()).t) - 1, "  blocks ", N[], "  error ", s2(norm(state(sim, "").r - r0)))
end
println("== First attempts, e = 0.8, tol 1e-6: rejections at the first step, first length accepted")
for hm in (1, 2, 10, 100, 1000), (A, n) in ((BS3, "BS3"), (DP5, "DP5"))
    sim = Simulation(Kep(0.8); h_max = hm, algorithm = A(reltol = 1e-6, abstol = 1e-9))
    init!(sim, set()); N[] = 0; step!(sim); S = n == "BS3" ? 4 : 7
    println(n, " h_max ", hm, "  attempts ", N[] / S, "  first step ", s2(sim.model.exec.clock.t))
end
println("== Bounce to t = 20 (6 events): error of |cos t|, by localization width and interpolant")
for tol in (1e-3, 1e-6, 1e-9), (A, n) in ((BS3, "BS3"), (DP5, "DP5")), (kw, w) in (((;), "reltol 1e-6"), ((; localization_abstol = 1e-13), "1e-13 s")), plain in (false, true)
    plain && n == "BS3" && continue
    Redstone.PLAIN_HERMITE[] = plain
    sim = Simulation(Bounce(); h_max = 10, algorithm = A(reltol = tol, abstol = tol / 1000), kw...)
    N[] = 0; init!(sim, set()); run!(sim; t_end = 20.0)
    println(n, plain ? "+Hermite " : " ", tol, "  width ", w, "  steps ", length(series(sim, reads()).t) - 1, "  error ", s2(abs(state(sim, "").q - abs(cos(20.0)))))
end
Redstone.PLAIN_HERMITE[] = false
println("== The aircraft, 120 s from off trim, h_max 1: steps, attempts-equivalent sweeps, gap in V to RK4 at 1/200")
sim0 = Simulation(Longitudinal(); h_max = 1//100)
sol = trim!(sim0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
cond = set(x = (V = 55.0, θ = sol.θ), u = (δe = sol.δe, δt = sol.δt))
fly(; kw...) = (s = Simulation(Longitudinal(); kw...); init!(s, cond); run!(s; t_end = 120.0); s)
ref = state(fly(h_max = 1//200), "").V
for tol in (1e-3, 1e-5, 1e-7), (A, n, S) in ((BS3, "BS3", 4), (DP5, "DP5", 7))
    s = fly(h_max = 1, algorithm = A(reltol = tol, abstol = tol / 1000)); t = series(s, reads()).t
    println(n, " ", tol, "  steps ", length(t) - 1, " (accepted stages ", S * (length(t) - 1), ")  longest ", s2(maximum(diff(t))), "  final gap ", s2(abs(state(s, "").V - ref)))
end
