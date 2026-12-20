include(joinpath(@__DIR__, "..", "wt", "test", "repl.jl"))
using Test
three() = Group((; s = Sum(sa = 1.0, sb = 1.0), g = Gain(2.0));
                input_wires = ("a" => "s/a", "b" => "s/b", "c" => "g/e"))
sim = Simulation(three(); Δt_frame = 1//10)
init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0)))
stage!(sim, "b" => 1.0); step!(sim)
stage!(sim, "a" => 2.0, "c" => 3.0); step!(sim)
trc = trace(sim)
@show trc.batches trc.frames
t2 = Simulation(three(); Δt_frame = 1//10)
init!(t2, set(u = (a = 0.0, b = 0.0, c = 0.0)))
replay!(t2, trc)
@show trace(t2).batches == trc.batches signal(t2, "", :c)
