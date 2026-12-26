# Work against accuracy under today's rule and the scaled one, over a range of tolerances.
# From the repo's root: julia --project=examples/test <this file>
include("rule.jl")
include("../../20261226_frame_removal/probes/models.jl")
using RedstoneExamples
import RedstoneExamples: Longitudinal, level_flight
import Redstone: Simulation, init!, run!, trim!, set, series, reads, get_output

rd(m) = state(m, "c").p
kw = (; Δt_frame = 1000, h_max = 1, h_min = 1//10^7, localization_budget = 1000, localization_tol = 1e-9, stop = 60.0)
LIMIT[] = 1.0
fine = Dict(last(fly(loop(1//10), rd; kw..., algorithm = BS3(reltol = 1e-10, abstol = 1e-13))))
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
function flight(; kw...)
    s = Simulation(Longitudinal(); kw...)
    init!(s, set(; x = (V = 55.0, θ = solution.θ), u = (δe = solution.δe, δt = solution.δt)))
    run!(s; t_end = 120.0)
    series(s, reads(V = get_output("", :V)))
end
reference = flight(Δt_frame = 1//100)
for reltol in (1e-3, 3e-4, 1e-4, 1e-5, 1e-6), limit in (1.0, 10.0)
    LIMIT[] = limit
    ATTEMPTS[] = 0
    l = last(fly(loop(1//10), rd; kw..., algorithm = BS3(; reltol, abstol = reltol / 1000)))
    oscillator = (ATTEMPTS[], sqrt(sum(abs2(v - fine[t]) for (t, v) in l if haskey(fine, t)) / count(p -> haskey(fine, p[1]), l)))
    ATTEMPTS[] = 0
    f = flight(; Δt_frame = 1, algorithm = BS3(; reltol, abstol = reltol / 1000), h_min = 1//10^6)
    aircraft = (ATTEMPTS[], maximum(abs(f(t).V - reference(t).V) for t in 0:120))
    println("reltol ", rpad(reltol, 7), limit == 1 ? "today  " : "scaled ", " oscillator, ticks 0.1 s: ", lpad(oscillator[1], 6), " attempts, rms error ",
            rpad(round(oscillator[2]; sigdigits = 2), 8), "  aircraft, frames 1 s: ", lpad(aircraft[1], 6), " attempts, max error ", round(aircraft[2]; sigdigits = 2))
end
