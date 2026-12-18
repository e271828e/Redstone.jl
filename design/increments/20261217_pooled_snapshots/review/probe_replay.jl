# Attribute the replay's allocation: the same replay with the log and trace off.
module ProbeReplay
using Test
include(joinpath(pwd(), "test", "repl.jl"))
include(joinpath(pwd(), "test", "utils.jl"))
chain3() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                 local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"),
                 input_wires = ("u" => "p/u",))
function main()
    rec = Simulation(chain3(); Δt_frame = 1//100)
    init!(rec, set(u = (u = 1.0,)))
    step!(rec; frames = 2500)
    trc = trace(rec)
    for kw in ((;), (; log_signals = false, log_status = false, trace = false), (; log_max = 64))
        rep = Simulation(chain3(); Δt_frame = 1//100)
        attach!(rep, Pad("q"), Readout(y = get_output("p", :y)))
        replay!(rep, trc; to_boundary = 100, kw...)
        short = @allocated replay!(rep, trc; to_boundary = 200, kw...)
        long = @allocated replay!(rep, trc; to_boundary = 1200, kw...)
        println(kw, ": replay! 1200 minus 200 boundaries: ", long - short, " B")
    end
end
end
ProbeReplay.main()
