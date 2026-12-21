using Redstone
import Redstone: AbstractBinding, AbstractDevice, Simulation, attach!, build, claims, is_input, loop, stage!
struct Stager <: AbstractDevice end
loop(::Stager, handle) = nothing
struct Claiming <: AbstractBinding end
is_input(::Claiming) = true
claims(::Claiming) = ("disturbance",)
handle = attach!(Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000), Stager(), Claiming())
function compiled(mi)
    mi === nothing || !isdefined(mi, :cache) && return false
    ci = mi.cache
    while true
        ci.owner === nothing && ci.max_world == typemax(UInt) && ci.invoke != C_NULL && return true
        isdefined(ci, :next) || return false
        ci = ci.next
    end
end
shims() = count(compiled, Base.specializations(only(methods(Redstone.stage_writes!))))
# PROBE: invalidate the image's compiled shim before the count, as a method a script defines could.
Base.isempty(::Tuple{Pair{String,Float64}}) = false
Base.cumulative_compile_timing(true); c0 = Base.cumulative_compile_time_ns()[1]
before = shims()
stage!(handle, "disturbance" => 0.1)
print(shims() - before, "  compile ", (Base.cumulative_compile_time_ns()[1] - c0) / 1e6, " ms")
