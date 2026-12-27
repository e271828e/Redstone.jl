# Chapter 3's adaptive flight under BS3 and DP5: steps, lengths over the flight, and the gap at 120 s and over whole seconds.
using Redstone, RedstoneExamples
import Redstone: Simulation, trim!, init!, run!, set, BS3, DP5, series, reads, get_output
import RedstoneExamples: Longitudinal, level_flight
s0 = Simulation(Longitudinal(); h_max = 1//100); sol = trim!(s0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
cond = set(x = (V = 55.0, θ = sol.θ), u = (δe = sol.δe, δt = sol.δt))
function fly(; land_at = (), kw...)
    s = Simulation(Longitudinal(); kw...); init!(s, cond; land_at); run!(s; t_end = 120.0); series(s, reads(V = get_output("", :V)))
end
r(x) = round(x; sigdigits = 3)
ref = fly(h_max = 1//200)
at(f) = [f.V[findfirst(≥(k - 1e-9), f.t)] for k in 0:120]
for A in (BS3, DP5), tol in (1e-2, 1e-3, 1e-4, 1e-5, 1e-6, 1e-7)
    f = fly(h_max = 1, algorithm = A(reltol = tol, abstol = tol / 1000)); g = fly(h_max = 1, land_at = 0:1:120, algorithm = A(reltol = tol, abstol = tol / 1000))
    d = diff(f.t); w(a, b) = extrema(d[(f.t[1:end-1] .≥ a) .& (f.t[1:end-1] .< b)])
    println(A, " ", tol, " steps ", length(d), " landed ", length(g.t) - 1, " max gap at seconds ", r(maximum(abs, at(g) - at(ref))), " end gap ", r(abs(f.V[end] - ref.V[end])),
        "  first ", r(d[1]), "  0-3 s ", r.(w(0, 3)), "  3-10 ", r.(w(3, 10)), "  10-60 ", r.(w(10, 60)), "  60-119 ", r.(w(60, 119)))
end
for hm in (2, 5, 10); f = fly(h_max = hm, algorithm = DP5()); println("DP5 h_max ", hm, " steps ", length(f.t) - 1, " longest ", r(maximum(diff(f.t))), " end gap ", r(abs(f.V[end] - ref.V[end]))); end
f = fly(h_max = 1, algorithm = DP5()); println("DP5 first steps ", r.(diff(f.t)[1:45]))
