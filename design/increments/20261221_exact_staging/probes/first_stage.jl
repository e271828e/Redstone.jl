# A device's first stage! in this fresh process: its wall time, the compile's share
# and the specializations of stage_writes! it adds. ARGS[1] is a label.
using Redstone
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, build, loop, is_input, claims, stage!
struct Dev <: AbstractDevice end
loop(::Dev, handle) = nothing
struct Bind <: AbstractBinding end
is_input(::Bind) = true
claims(::Bind) = ("disturbance",)
sim = Simulation(build(Redstone.workload_loop()); Δt_frame = 1//1000)
handle = attach!(sim, Dev(), Bind())
specializations() = count(!isnothing, Base.specializations(only(methods(Redstone.stage_writes!))))
before = specializations()
Base.cumulative_compile_timing(true)
c0 = Base.cumulative_compile_time_ns()[1]
t0 = time_ns()
stage!(handle, "disturbance" => 0.1)
t1 = time_ns()
c1 = Base.cumulative_compile_time_ns()[1]
t2 = time_ns()
stage!(handle, "disturbance" => 0.2)
t3 = time_ns()
println(ARGS[1], " first ", (t1 - t0) / 1e6, " ms compile ", (c1 - c0) / 1e6, " ms second ", (t3 - t2) / 1e6,
        " ms specializations before ", before, " added ", specializations() - before)
