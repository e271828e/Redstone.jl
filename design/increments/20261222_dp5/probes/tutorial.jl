using Redstone, RedstoneExamples
import Redstone: Simulation, trim!, init!, run!, set, BS3, series, reads, get_output, state
import RedstoneExamples: Longitudinal, level_flight
s0 = Simulation(Longitudinal(); h_max = 1//100); sol = trim!(s0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
for tol in (1e-3, 1e-4, 1e-5)
    s = Simulation(Longitudinal(); h_max = 1, algorithm = BS3(reltol = tol, abstol = tol / 1000)); init!(s, set(x = (V = 55.0, θ = sol.θ), u = (δe = sol.δe, δt = sol.δt))); run!(s; t_end = 120.0)
    r = series(s, reads(V = get_output("", :V))); println(tol, " ", length(r.t) - 1, " ", repr(r.V[end]), " first ", repr(r.t[2]))
end
