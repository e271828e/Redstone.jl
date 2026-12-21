using Redstone
import Redstone: AbstractBinding, AbstractDevice, Simulation, attach!, build, claims, is_input, loop, stage!
struct Stager <: AbstractDevice end
loop(::Stager, handle) = nothing
struct Claiming <: AbstractBinding end
is_input(::Claiming) = true
claims(::Claiming) = ("disturbance",)
handle = attach!(Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000), Stager(), Claiming())
compiled(mi) = mi !== nothing && isdefined(mi, :cache) && mi.cache.invoke != C_NULL
shims() = count(compiled, Base.specializations(only(methods(Redstone.stage_writes!))))
before = shims()
stage!(handle, "disturbance" => 0.1)
print(shims() - before)
