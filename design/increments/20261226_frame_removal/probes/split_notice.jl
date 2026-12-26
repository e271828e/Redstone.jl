# A `BS3` run in one call against the same run split into calls, as today and with a
# discontinuity notice raised at each call's start.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: Simulation, init!, step!, latest, discontinuity!
sim = Simulation(osc(); Δt_frame = 1//10, h_min = 1//10^6, algorithm = BS3())
go(per, notice) = (init!(sim); for _ in 1:(600 ÷ per); notice && discontinuity!(sim.model.stepper); step!(sim; frames = per); end; (latest(sim).boundary, state(sim.model, "c").p))
println("one call of 600 frames       ", go(600, false))
println("600 calls, as today          ", go(1, false))
println("600 calls, a notice at each  ", go(1, true))
println("60 calls, a notice at each   ", go(10, true))
