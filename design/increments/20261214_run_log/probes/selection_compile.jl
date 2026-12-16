# The compile cost of a new selection at a door, in a fresh process.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const REPO = ARGS[1]
include(joinpath(REPO, "test", "imports.jl")); include(joinpath(REPO, "test", "fixtures.jl"))
sim = Simulation(feedback_model(); Δt_frame = 1//100)
init!(sim, set(u = (ref = 0.0,)))
sets = (reads(a = get_output("sum", :e)), reads(b = get_output("sum", :e)), reads(c = get_output("plant", :y)))
for (label, kw) in (("first whole", (;)), ("first selection", (; log_signals = sets[1])),
                    ("same set again", (; log_signals = sets[1])),
                    ("same cell, new label", (; log_signals = sets[2])),
                    ("another cell", (; log_signals = sets[3])))
    t = @elapsed init!(sim, set(u = (ref = 0.0,)); kw...)
    println(rpad(label, 24), round(t * 1e3; digits = 2), " ms")
end
