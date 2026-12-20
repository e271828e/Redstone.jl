# The log's index list under `log_max = Inf` and under a finite bound: its
# length at the door and after 4000 frames, and whether its buffer moved.
# Run from the repository root:
#   julia --project=test --startup-file=no <this file> "$PWD"
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const R = Redstone
root = ARGS[1]
include(joinpath(root, "test", "imports.jl")); include(joinpath(root, "test", "fixtures.jl"))
fed(c, face) = Group((; c = c); input_wires = ("in" => "c/$face",))
for bound in (Inf, 1000)
    sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
    init!(sim, set(u = (in = 1.0,)); log_max = bound)
    run_log = sim.run.log
    at_door, buffer = length(run_log.order), pointer(run_log.order)
    step!(sim; frames = 4000)
    println((log_max = bound, order_at_door = at_door, order_now = length(run_log.order),
             n_order = run_log.n_order, moved = buffer != pointer(run_log.order)))
end
