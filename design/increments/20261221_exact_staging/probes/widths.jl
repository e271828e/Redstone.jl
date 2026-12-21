# Bytes of a clean stage! by pair count, literal and splatted, on both writers.
using Redstone
import Redstone: stage!, Simulation, Group, init!, set, step!, Library, attach!, AbstractDevice, AbstractBinding, loop, is_input, is_greedy, claims
struct Dev <: AbstractDevice end
loop(::Dev, handle) = nothing
struct Bind <: AbstractBinding end
is_input(::Bind) = true
is_greedy(::Bind) = true
faces = ["f$i" for i in 1:96]
names = Tuple(Symbol(:s, i) for i in 1:48)
model() = Group(NamedTuple{names}(ntuple(_ -> Library.SumJunction{Float64,2}(), 48));
                input_wires = Tuple("f$i" => "s$((i+1)÷2)/in$(isodd(i) ? 1 : 2)" for i in 1:96))
zero_u() = set(u = NamedTuple(Symbol(f) => 0.0 for f in faces))
harness = Simulation(model(); Δt_frame = 1//10); init!(harness, zero_u())
sim = Simulation(model(); Δt_frame = 1//10); handle = attach!(sim, Dev(), Bind()); init!(sim, zero_u())
splat(t, writes) = stage!(t, writes...)
bytes(f, args...) = (r = Ref{Any}(); f(args...); f(args...); @allocated(r[] = f(args...)))
for n in (1, 8, 31, 32, 33, 34, 48, 64, 65, 96)
    @eval literal(t, ::Val{$n}) = stage!(t, $((:($(faces[i]) => $(Float64(i))) for i in 1:n)...))
    writes = ntuple(i -> faces[i] => Float64(i), n)
    row = [Base.invokelatest(bytes, f, a...) for t in (harness, handle) for (f, a) in ((literal, (t, Val(n))), (splat, (t, writes)))]
    println("n = ", lpad(n, 2), "  harness literal ", row[1], " splatted ", row[2], "  handle literal ", row[3], " splatted ", row[4])
end
# Pair types and keys, one pair.
one(t, p) = stage!(t, p)
for (name, p) in ("String key" => ("f1" => 1.0), "Symbol key" => (:f1 => 1.0), "SubString key" => (SubString("xf1", 2) => 1.0),
                  "Pair{String,Any}" => Pair{String,Any}("f1", 1.0))
    println(rpad(name, 18), " harness ", bytes(one, harness, p), "  handle ", bytes(one, handle, p))
end
d = Dict{String,Any}("f1" => 1.0, "f2" => 2.0)
fromdict(t, d) = stage!(t, d...)
println("Dict{String,Any}, two pairs, splatted: harness ", bytes(fromdict, harness, d), "  handle ", bytes(fromdict, handle, d))
d = Dict("f1" => 1.0, "f2" => 2.0)
println("Dict{String,Float64}, two pairs, splatted: harness ", bytes(fromdict, harness, d), "  handle ", bytes(fromdict, handle, d))
v = ["f1" => 1.0, "f2" => 2.0]
println("Vector of two pairs, splatted: harness ", bytes(fromdict, harness, v), "  handle ", bytes(fromdict, handle, v))
