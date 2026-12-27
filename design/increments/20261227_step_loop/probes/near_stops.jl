# `land_at` instants that miss a tick by rounding, on the shipped loop. Ticks every 0.1 s, for
# 60 s. "As written" cuts at every instant, by a session's redefinition of `_reached`.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: RK4, Simulation, init!, run!, latest
added = let t = 0.0; [t += 0.1 for _ in 1:700] end
sets = ("none" => Float64[], "k/10" => [k / 10 for k in 1:700], "k * 0.1" => [k * 0.1 for k in 1:700], "t += 0.1" => added)
methods = ("RK4" => (; algorithm = RK4(), h_max = 1//10), "BS3" => (; algorithm = BS3(), h_min = 1//10^6, h_max = 1))
function table(rule)
    for (method, kw) in methods, (name, land_at) in sets
        # the width of the design's probe, 1e-9 of a 1000 s frame
        sim = Simulation(loop(1//10)(); localization_budget = 1000, localization_abstol = 1e-6, kw...)
        init!(sim; land_at)
        run!(sim; t_end = 60.0)
        println(method, "  ", rpad(name, 9), rule, ": boundaries ", lpad(latest(sim).boundary, 5),
                "  p at the end ", state(sim, "c").p, "  t ", latest(sim).t)
    end
end
table("4 ulps")
@eval Redstone _reached(t::Float64, instant::Float64, t₀::Float64) = t ≥ instant
Base.invokelatest(table, "as written")
