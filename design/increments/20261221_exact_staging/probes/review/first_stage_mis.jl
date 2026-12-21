# What the image holds for `stage_writes!`, and what a device's first stage! adds or compiles.
using Redstone
const M = only(methods(Redstone.stage_writes!))
function list(label)
    println("-- ", label)
    for mi in Base.specializations(M)
        mi === nothing && continue
        cis = Any[]
        if isdefined(mi, :cache)
            ci = mi.cache
            while true
                push!(cis, (ci.min_world, ci.max_world, ci.invoke != C_NULL, isdefined(ci, :inferred) && ci.inferred !== nothing))
                isdefined(ci, :next) || break
                ci = ci.next
            end
        end
        println("   ", mi.specTypes.parameters[2:end], "  code instances (min, max, invoke set, inferred): ", cis)
    end
end
list("after using Redstone")
import Redstone: AbstractBinding, AbstractDevice, Simulation, attach!, build, claims, is_input, loop, stage!
struct Stager <: AbstractDevice end
loop(::Stager, handle) = nothing
struct Claiming <: AbstractBinding end
is_input(::Claiming) = true
claims(::Claiming) = ("disturbance",)
handle = attach!(Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000), Stager(), Claiming())
list("after attach!")
Base.cumulative_compile_timing(true)
c0 = Base.cumulative_compile_time_ns()[1]
stage!(handle, "disturbance" => 0.1)
c1 = Base.cumulative_compile_time_ns()[1]
list("after the device's first stage!")
println("compile time of the first stage!: ", (c1 - c0) / 1e6, " ms")
