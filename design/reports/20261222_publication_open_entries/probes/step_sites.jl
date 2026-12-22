# Where the allocations of a one-frame `step!` come from, over three calls. Run as `step_and_growth.jl`.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, Profile
const R = Redstone
root = ARGS[1]
include(joinpath(root, "test", "imports.jl")); include(joinpath(root, "test", "fixtures.jl"))
fed(c, face) = Group((; c = c); input_wires = ("in" => "c/$face",))
sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
init!(sim, set(u = (in = 1.0,)); log_max = 1000)
f(s) = step!(s)
for _ in 1:1500; f(sim); end
Profile.Allocs.clear()
Profile.Allocs.@profile sample_rate=1.0 (for _ in 1:3; f(sim); end)
for a in Profile.Allocs.fetch().allocs
    fr = [string(s.func, "@", basename(string(s.file)), ":", s.line) for s in a.stacktrace if occursin("Redstone", string(s.file))]
    println(a.size, " ", a.type, "  ", join(first(fr, 4), " < "))
end
