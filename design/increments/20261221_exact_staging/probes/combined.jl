using Redstone
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, build, claims, is_input, loop, stage!
struct Stager <: AbstractDevice end
loop(::Stager, handle) = nothing
struct Claiming <: AbstractBinding end
is_input(::Claiming) = true
claims(::Claiming) = ("disturbance",)
harnessed = Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000)
stage!(harnessed, "disturbance" => 0.1)
rostered = Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000)
handle = attach!(rostered, Stager(), Claiming())
stage!(handle, "disturbance" => 0.1)
