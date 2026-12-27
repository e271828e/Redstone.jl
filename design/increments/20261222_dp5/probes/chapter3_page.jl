# The page's own `fly`, `gap` and figure window, under DP5.
using Redstone, RedstoneExamples, Statistics
import Redstone: Simulation, trim!, init!, run!, set, BS3, DP5, series, reads, get_output
import RedstoneExamples: Longitudinal, level_flight
s0 = Simulation(Longitudinal(); h_max = 1//100); solution = trim!(s0, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
function fly(; land_at = (), keywords...)
    sim = Simulation(Longitudinal(); keywords...)
    init!(sim, set(x = (V = 55.0, θ = solution.θ), u = (δe = solution.δe, δt = solution.δt)); land_at)
    run!(sim; t_end = 120.0); series(sim, reads(V = get_output("", :V)))
end
gap(flight, h = 1//100) = (reference = fly(h_max = h, land_at = flight.t); maximum(abs(flight(t).V - reference(t).V) for t in flight.t))
for (A, tols) in ((BS3, (1e-3,)), (DP5, (1e-3, 1e-4, 1e-5)))
    for reltol in tols
        f = fly(h_max = 1, algorithm = A(; reltol, abstol = reltol / 1000)); println(A, " ", reltol, " steps ", length(f.t) - 1, " gap ", gap(f), " gap to 5 ms ", gap(f, 1//200))
    end
end
f = fly(h_max = 1, algorithm = DP5()); d = diff(f.t); t = f.t[1:end-1]
println("first ", d[1], "; 3 to 10 s: ", extrema(d[3 .≤ t .< 10]), "; after 10 s: extrema ", extrema(d[10 .≤ t .< 119]), " quartiles ", quantile(d[10 .≤ t .< 119], [0.25, 0.5, 0.75]), "; steps ≥ 0.99: ", count(≥(0.99), d), "; in the figure ", count(<(10), t))
g = fly(h_max = 10, algorithm = DP5()); println("h_max 10: longest ", maximum(diff(g.t)), " end t ", g.t[end])
