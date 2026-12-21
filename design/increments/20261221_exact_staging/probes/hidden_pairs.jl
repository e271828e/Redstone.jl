using Redstone, Redstone.Library, StaticArrays
using Redstone: stage!, Simulation, Group, AbstractComponent, init!, set, step!, latest, signal
import Redstone: x_init, u_types, y_types, y_feedthrough
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, on = Bool, c = SVector{3,Float64})
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.c[1],)
sim = Simulation(Group((; m = Sink()); input_wires = ("a"=>"m/a","on"=>"m/on","c"=>"m/c")); Δt_frame=1//10)
init!(sim, set(u=(a=0.0,on=false,c=SVector(0.0,0.0,0.0))))
elts(x) = [typeof(p) for p in x]
d = Dict{String,Any}("a"=>1.0,"on"=>true)
println("Dict{String,Any}:            ", elts(d))
println("Dict(mixed literal):         ", elts(Dict("a"=>1.0,"on"=>true)))
println("pairs((a=1.0,b=2.0)):        ", elts(pairs((a=1.0,b=2.0))))
println("pairs((a=1.0,on=true)):      ", elts(pairs((a=1.0,on=true))))
println("[\"a\"=>1.0,\"on\"=>true]:       ", elts(["a"=>1.0,"on"=>true]))
println("(k=>v for (k,v) in dict):    ", elts(k=>v for (k,v) in d))
# a generic bridge: raw JSON-like values, the declared type read off the snapshot
raw = Dict{String,Any}("a"=>1, "on"=>true, "c"=>Any[1, 2.5, 3])
types = Dict(f => typeof(signal(latest(sim), "", Symbol(f))) for f in keys(raw))
println("types off the snapshot: ", types)
bridge!(sim, raw, types) = (for (f, v) in raw; stage!(sim, f => convert(types[f], v)); end; nothing)
bridge!(sim, raw, types); println("generic bridge, a call per face: ", @allocated(bridge!(sim, raw, types)), " B")
bridge1!(sim, raw, types) = stage!(sim, (f => convert(types[f], v) for (f, v) in raw)...)
bridge1!(sim, raw, types); println("generic bridge, one batch:       ", @allocated(bridge1!(sim, raw, types)), " B")
known!(sim, raw) = stage!(sim, "a" => Float64(raw["a"]::Int), "on" => raw["on"]::Bool)
known!(sim, raw); println("known faces, asserted:           ", @allocated(known!(sim, raw)), " B")
step!(sim); println(signal(sim,"",:a), " ", signal(sim,"",:on), " ", signal(sim,"",:c))
