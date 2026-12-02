# Cold review probe r03: when do the declared type and the value's type print alike?
# A module re-evaluated at the REPL (a script included twice) gives two types one printed name.
using Test
include(joinpath(pwd(), "test", "utils.jl"))
module R03
using Redstone
import Redstone: AbstractComponent, x_init, u_types, y_types, y_direct, Simulation, init!, set, stage!,
    diagnostics, message, ConditionResolution
module M
@enum Mode OFF ON
end
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (mode = M.Mode,)
y_types(::Sink) = (out = Float64,)
y_direct(::Sink, (; u)) = (out = 0.0,)
sim = Simulation(Sink(); Δt_frame = 1//10)
init!(sim, set(u = (mode = M.OFF,)))
old_on = M.ON
@eval module M          # the script included again
@enum Mode OFF ON
end
err = try stage!(sim, "mode" => M.ON); nothing catch e; e end
println("stage!: ", message(only(diagnostics(err))))
println("alike: ", string(only(diagnostics(err)).related) == string(typeof(only(diagnostics(err)).value)))
err = try init!(sim, set(u = (mode = M.ON,))); nothing catch e; e end
println("init! (ConditionResolution, the same spelling): ", message(only(diagnostics(err))))
end
