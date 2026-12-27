# A `BS3` run in one call against the same run split into 600 calls, on the shipped loop, as it
# is and with a discontinuity notice raised at each call's start.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: Simulation, init!, step!, latest, discontinuity!
for h_max in (1//10, 1), land_at in ((), 0:0.1:60)
    sim = Simulation(osc(); h_max, h_min = 1//10^6, algorithm = BS3())
    function go(n, notice)
        init!(sim; land_at)
        for k in 1:n
            latest(sim).t < k * 60 / n || continue      # a step longer than a call passed it
            notice && discontinuity!(sim.model.stepper)
            step!(sim; t_until = k * 60 / n)
        end
        (latest(sim).boundary, latest(sim).t, state(sim.model, "c").p)
    end
    println("h_max = ", h_max, ", land_at every ", land_at == () ? "none" : "0.1 s")
    println("  one call                     ", go(1, false))
    println("  600 calls                    ", go(600, false))
    println("  600 calls, a notice at each  ", go(600, true))
    println("  60 calls, a notice at each   ", go(60, true))
end
