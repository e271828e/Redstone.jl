using Redstone, StaticArrays
import Redstone: Group, Simulation, init!, step!, set, signal, build, Build, u_types, y_types
import Redstone.Library: Junction, Constant, pack, resolve_names

println("--- why the brace form failed: the frames under the build's TypeError")
bad = Junction{Float64, SVector{(:h, :V), Float64}, (:h, :V)}(pack)
println(typeof(bad)); println("y_types = ", y_types(bad))
m = Group((; a = Constant(1.0), b = Constant(2.0), p = bad); local_wires = ("a/y" => "p/h", "b/y" => "p/V"))
try build(m) catch e
    println(first(sprint(showerror, e), 200))
    for frame in stacktrace(catch_backtrace())[1:12]
        println("   ", frame.func, "  ", basename(string(frame.file)), ":", frame.line)
    end
end

println("--- the alias with the names ahead of the length")
const Pack2{V, P, N} = Junction{V, SVector{N, V}, P, typeof(pack)}
(::Type{Pack2{V, P}})() where {V, P} = Pack2{V, P, length(resolve_names(Val(:in), Val(P)))}(pack)
counted, named = Pack2{Float64, 2}(), Pack2{Float64, (:h, :V)}()
@show Pack2{Float64, (:h, :V)}
@show typeof(counted) typeof(named)
@show counted isa Pack2{Float64, 2} named isa Pack2{Float64, (:h, :V)} named isa Pack2{Float64, 2}
@show u_types(named) y_types(named)
for c in (() -> Pack2{Float64, 0}(), () -> Pack2{Float64, ()}(), () -> Pack2{Float64, (:h, :h)}(), () -> Pack2{Float64, 2.0}())
    try c(); println("CONSTRUCTED") catch e; println(first(sprint(showerror, e), 160)) end
end
model = Group((; a = Constant(1.0), b = Constant(2.0), p = named); local_wires = ("a/y" => "p/h", "b/y" => "p/V"))
sim = Simulation(model; Δt_frame = 1//10); init!(sim, set()); step!(sim; t_plus = 0.2)
@show signal(sim, "p") build(model; activations = (Float64, Redstone.LinearizeDual)) isa Build
labels = (:V, :γ, :θ)
@show typeof(Pack2{Float64, labels}())
