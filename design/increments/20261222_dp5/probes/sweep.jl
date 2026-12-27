# Bounce at q = 0 from phase φ: the crossing is at π/2 - φ, the state at t = 2 is analytic. Medians over 24 phases.
using Redstone, Statistics
import Redstone: AbstractComponent, x_init, m_init, y_types, y_state, x_deriv, state_events, StateEvent, Simulation, init!, run!, set, BS3, DP5, series, reads, state
struct Bounce <: AbstractComponent end
x_init(::Bounce) = (q = 1.0, v = 0.0); m_init(::Bounce) = (n = 0,); y_types(::Bounce) = (q = Float64,)
y_state(::Bounce, (; x)) = (q = x.q,); x_deriv(::Bounce, (; x)) = (q = x.v, v = -x.q)
g(::Bounce, (; x)) = -x.q
hd(::Bounce, (; x, m)) = (x = (q = x.q, v = -x.v), m = (n = m.n + 1,))
state_events(::Bounce) = (hit = StateEvent(g, hd; localized = true),)
f(x) = string(round(x; sigdigits = 2))
function err(A, tol, kw, φ)
    sim = Simulation(Bounce(); h_max = 10, algorithm = A(reltol = tol, abstol = tol), kw...)
    init!(sim, set(x = (q = cos(φ), v = -sin(φ)))); run!(sim; t_end = 2.0); s = state(sim, "")
    hypot(s.q + cos(2 + φ), s.v - sin(2 + φ)), length(series(sim, reads()).t) - 1
end
phases = range(0, 0.6; length = 24)
for A in (BS3, DP5), k in 4:(A === BS3 ? 9 : 11)
    tol = 10.0^-k; out = String[]
    for (label, kw, plain) in (("default", (;), false), ("tight", (; localization_abstol = 1e-14), false), ("default+Hermite", (;), true), ("tight+Hermite", (; localization_abstol = 1e-14), true))
        plain && A === BS3 && continue
        Redstone.PLAIN_HERMITE[] = plain
        r = [err(A, tol, kw, φ) for φ in phases]
        push!(out, "$label $(f(median(first.(r)))) (max $(f(maximum(first.(r)))))")
        label == "default" && push!(out, "steps $(round(Int, median(last.(r))))")
    end
    println(A, " 1e-$k  ", join(out, " | "))
end
