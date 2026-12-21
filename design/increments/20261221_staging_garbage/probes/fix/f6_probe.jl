using Redstone
import Redstone: AbstractDevice, AbstractBinding, is_input, claims, loop, Simulation, attach!, init!, set, stage!
mutable struct Knob <: AbstractDevice end
loop(::Knob, handle) = nothing
struct Disturbance <: AbstractBinding end
is_input(::Disturbance) = true
claims(::Disturbance) = ["disturbance"]
Redstone.workload()
println(stderr, "=== MARK workload done")
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
handle = attach!(sim, Knob(), Disturbance())
init!(sim, set(u = (disturbance = 0.0,)))
println(stderr, "=== MARK attach done")
stage!(handle, "disturbance" => 0.2)
println(stderr, "=== MARK stage done")
