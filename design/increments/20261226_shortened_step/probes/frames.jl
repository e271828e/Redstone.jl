# What shortens the steps of the tutorial's flight, a continuous model with nothing due: its 1 s
# frames against one 1000 s frame, under today's rule and the scaled one.
# From the repo's root: julia --project=examples/test <this file>
include("rule.jl")
using Redstone, RedstoneExamples
import RedstoneExamples: Longitudinal, level_flight
import Redstone: Simulation, init!, run!, trim!, set, series, reads, get_output, BS3
const LOG = Tuple{Float64,Float64}[]          # (proposal, length offered)
Redstone.eval(quote
    @inline function _shaped(model::Model, proposal::Float64, t, t_limit)
        remaining = t_limit - t; steps = _shaped_steps(model, proposal, t, t_limit)
        h = steps == 1 ? remaining : remaining / steps
        push!($LOG, (proposal, Float64(h))); h
    end
end)
sim = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
function flight(; kw...)
    s = Simulation(Longitudinal(); algorithm = BS3(), h_min = 1//1000, kw...)
    init!(s, set(; x = (V = 55.0, θ = solution.θ), u = (δe = solution.δe, δt = solution.δt)))
    empty!(LOG); ATTEMPTS[] = 0; run!(s; t_end = 120.0); s.model.exec.clock.t
end
for (name, kw) in (("1 s frames", (; Δt_frame = 1)), ("one 1000 s frame", (; Δt_frame = 1000, h_max = 1))), limit in (1.0, 10.0)
    LIMIT[] = limit; t = flight(; kw...)
    ratios = sort([p / h for (p, h) in LOG if isfinite(p)])
    println(rpad(name, 18), limit == 1 ? "today " : "scaled", "  to ", t, " s: ", ATTEMPTS[], " attempts; proposal / length tried, median ",
            round(ratios[end ÷ 2]; digits = 4), ", largest ", round(ratios[end]; digits = 2))
    name == "1 s frames" && println("    frame from about 60 s: ", [round.(x; digits = 3) for x in LOG[end÷2:end÷2+5]])
end
