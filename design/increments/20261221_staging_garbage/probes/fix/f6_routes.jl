using Redstone
import Redstone: AbstractDevice, AbstractBinding, is_input, claims, loop, Simulation, build, attach!, stage!

mutable struct Knob <: AbstractDevice end
loop(::Knob, handle) = nothing
struct Disturbance <: AbstractBinding end
is_input(::Disturbance) = true
claims(::Disturbance) = ["disturbance"]

sim = Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000)
stage!(sim, "disturbance" => 0.1)
handle = attach!(sim, Knob(), Disturbance())
stage!(handle, "disturbance" => 0.1)
