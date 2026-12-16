# An epoch-caused edge on a model with continuous state: a Stamper on a root
# input beside a plant. Prints the plant's state after the edge's frame.
#   julia --startup-file=no --project=<tree>/test rv_epoch.jl <tree> <tag>
tree, tag = ARGS[1], ARGS[2]
include(joinpath(tree, "test", "repl.jl"))
rig = Group((; p = Sawtooth(0.3), s = Stamper(0.5)); input_wires = ("sig" => "s/sig",))
sim = Simulation(rig; Δt_frame = 1//10)
init!(sim, set(u = (sig = 0.0,)))
step!(sim; frames = 3)
stage!(sim, "sig" => 1.0)
step!(sim; frames = 3)
println(tag, " fired=", modes(sim, "s").count, " t_fired=", modes(sim, "s").t_fired,
        " sawtooth q=", state(sim, "p").q, " expected ", 0.3 * 0.6)
