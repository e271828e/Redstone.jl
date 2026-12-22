# Whether the index list under `log_max = Inf` ever differs from `2:(n_order + 1)`. Run as `step_and_growth.jl`.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const R = Redstone
root = ARGS[1]
include(joinpath(root, "test", "imports.jl")); include(joinpath(root, "test", "fixtures.jl"))
fed(c, face) = Group((; c = c); input_wires = ("in" => "c/$face",))
for every in (1, 2, 3, 7), n in (1, 2, 50, 4001)
    sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
    init!(sim, set(u = (in = 1.0,)); log_max = Inf, log_every = every)
    step!(sim; frames = n)
    l = sim.run.log
    println((; every, n, live = l.live, n_order = l.n_order, n_slots = l.n_slots, consecutive = l.order[1:l.n_order] == 2:(l.n_order + 1)))
end
