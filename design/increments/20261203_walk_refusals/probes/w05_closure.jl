# An isbits closure as a port value: what the walk does with it at the tip and
# on the prototype. A `Constant` emits it, a consumer calls it, and a frame runs.
module W05
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque
struct Caller <: AbstractComponent end
x_init(::Caller) = nothing
u_types(::Caller) = (f = Any,)
y_types(::Caller) = (s = Float64,)
y_feedthrough(::Caller, (; u)) = (s = u.f(1.0),)
for (label, fn) in (("captures a Float64", let k = 2.0; x -> k * x end),
                    ("captures nothing", x -> 2x),
                    ("captures a String", let k = "2"; x -> parse(Float64, k) * x end))
    F = typeof(fn)
    println("\n--- closure ", label, ": isbits ", isbitstype(F), ", opaque ", _opaque(F),
            ", fields ", fieldtypes(F))
    isdefined(Redstone, :rebuild_position) && println("  rebuild_position: ", Redstone.rebuild_position(F))
    model = Group((; c = Constant(fn), u = Caller()); local_wires = ("c/y" => "u/f",))
    try
        sim = Simulation(model; Δt_frame = 1//10)
        init!(sim)
        step!(sim; t_plus = 0.1)
        println("  ran a frame, s = ", signal(sim, "u", :s))
    catch err
        println("  ", typeof(err), ": ", first(sprint(showerror, err), 200))
    end
end
end
