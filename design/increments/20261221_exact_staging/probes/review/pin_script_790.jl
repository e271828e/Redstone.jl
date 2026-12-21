using Redstone
import Redstone: AbstractBinding, AbstractDevice, Simulation, attach!, build, claims, is_input, loop, stage!
struct Stager <: AbstractDevice end
loop(::Stager, handle) = nothing
struct Claiming <: AbstractBinding end
is_input(::Claiming) = true
claims(::Claiming) = ("disturbance",)
handle = attach!(Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000), Stager(), Claiming())
function compiled(mi)
    (mi === nothing || !isdefined(mi, :cache)) && return false
    ci = mi.cache
    while true
        ci.owner === nothing && ci.max_world == typemax(UInt) && ci.invoke != C_NULL && return true
        isdefined(ci, :next) || return false
        ci = ci.next
    end
end
shims() = count(compiled, Base.specializations(only(methods(Redstone.stage_writes!))))
before = shims()
stage!(handle, "disturbance" => 0.1)
print(shims() - before)
