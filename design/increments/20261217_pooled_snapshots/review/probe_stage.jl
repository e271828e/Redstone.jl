# Does stage!(sim, …) allocate, and so reach a safepoint, as D-541's count of
# the calls beside a run assumes for the ones it leaves out? Run from a tree's root:
#   julia --startup-file=no --project=test review/probe_stage.jl
module ProbeStage
using Test
include(joinpath(pwd(), "test", "repl.jl"))
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone
chain3() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                 local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"),
                 input_wires = ("u" => "p/u",))

function main()
    sim = Simulation(chain3(); Δt_frame = 1//10)
    init!(sim, set(u = (u = 1.0,)))
    stage!(sim, "u" => 2.0)
    println("stage!(sim, \"u\" => 2.0): ", allocated_bytes(stage!, sim, "u" => 3.0), " B")
    println("pause!/resume! pair: ", (@allocated (pause!(sim); resume!(sim))), " B")
    println("latest(sim), same boundary: ", allocated_bytes(latest, sim), " B")
end
end
ProbeStage.main()
