# The bytes of a one-frame `step!`, and the worst `push!` of a plain index vector grown to 3.6 million entries.
# Run from the repository root:
#   julia --project=test --startup-file=no <this file> "$PWD"
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const R = Redstone
root = ARGS[1]
include(joinpath(root, "test", "imports.jl")); include(joinpath(root, "test", "fixtures.jl"))
fed(c, face) = Group((; c = c); input_wires = ("in" => "c/$face",))
sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
init!(sim, set(u = (in = 1.0,)); log_max = 1000)
f(s) = step!(s)
g(s) = step!(s; frames = 1)
h(s) = step!(s; frames = 10)
for _ in 1:600; f(sim); g(sim); h(sim); end
println("step!(sim) ", @allocated(f(sim)), "  frames=1 ", @allocated(g(sim)), "  frames=10 ", @allocated(h(sim)))
# growth of a plain index vector: the worst single push!
function grow(n)
    v = Int[]; worst = Tuple{UInt64,Int}[]
    for i in 1:n
        t = time_ns(); push!(v, i); d = time_ns() - t
        d > 200_000 && push!(worst, (d, i))
    end
    worst
end
grow(10); 
for _ in 1:3
    println([(round(d/1e6, digits=2), i) for (d, i) in grow(3_600_000)])
end
