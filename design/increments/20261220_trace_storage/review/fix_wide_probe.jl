# Bounded attempt: a root input whose record passes 1 MiB.
using Redstone
import Redstone: AbstractComponent, x_init, u_types, y_types, y_feedthrough, Group, set, init!,
    stage!, step!, trace, Simulation

t0 = time()
using StaticArrays
const Wide = SVector{129, SVector{1024,Float64}}     # 1 MiB and 8 KiB
println("sizeof ", sizeof(Wide))
wide_value(k) = Wide(ntuple(_ -> SVector{1024,Float64}(ntuple(_ -> Float64(k), 1024)), 129))
struct WideIn <: AbstractComponent end
x_init(::WideIn) = nothing
u_types(::WideIn) = (w = Wide,)
y_types(::WideIn) = (s = Float64,)
y_feedthrough(::WideIn, _) = (s = 1.0,)
root() = Group((; k = WideIn()); input_wires = ("w" => "k/w",))
sim = Simulation(root(); Δt_frame = 1//10)
println("built ", time() - t0)
init!(sim, set(u = (w = wide_value(0),)); log_signals = false)
println("init ", time() - t0, " page_bytes ", sim.run.trace.page_bytes)
stage!(sim, "w" => wide_value(3))
step!(sim)
println("step ", time() - t0)
trc = trace(sim)
println("trace ", time() - t0, " ", length(trc.batches), " ", only(trc.batches[1].entries).second == wide_value(3))
