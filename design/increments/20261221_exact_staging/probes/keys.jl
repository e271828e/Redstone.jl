# Whether user code runs inside a stage!: a key of the user's type, a value whose
# type overloads convert, ==, hash, show, getproperty.
using Redstone
import Redstone: stage!, Simulation, Group, init!, set, step!, Library, attach!, AbstractDevice, AbstractBinding, loop, is_input, claims
const LOG = Symbol[]
struct Key; s::String; end
Base.print(io::IO, k::Key) = (push!(LOG, :print); print(io, k.s))
struct Key2; s::String; end
Base.Symbol(k::Key2) = (push!(LOG, :Symbol); Symbol(k.s))
struct StrKey <: AbstractString; s::String; end
Base.ncodeunits(k::StrKey) = (push!(LOG, :ncodeunits); ncodeunits(k.s))
Base.codeunit(k::StrKey) = codeunit(k.s)
Base.codeunit(k::StrKey, i::Integer) = codeunit(k.s, i)
Base.isvalid(k::StrKey, i::Integer) = isvalid(k.s, i)
Base.iterate(k::StrKey, i::Integer = 1) = (push!(LOG, :iterate); iterate(k.s, i))
struct Val0; x::Float64; end
Base.convert(::Type{Float64}, v::Val0) = (push!(LOG, :convert); v.x)
Base.:(==)(a::Val0, b::Val0) = (push!(LOG, :eq); true)
Base.show(io::IO, v::Val0) = (push!(LOG, :show); print(io, "Val0"))
Base.getproperty(v::Val0, s::Symbol) = (push!(LOG, :getproperty); getfield(v, s))
struct Dev <: AbstractDevice end
loop(::Dev, handle) = nothing
struct Bind <: AbstractBinding end
is_input(::Bind) = true
claims(::Bind) = ("a",)
sim = Simulation(Group((; g = Library.SumJunction{Float64,2}()); input_wires = ("a"=>"g/in1","b"=>"g/in2")); Δt_frame=1//10)
h = attach!(sim, Dev(), Bind())
init!(sim, set(u=(a=0.0,b=0.0)))
locked = Ref(false)
function report(name, f)
    empty!(LOG)
    try f() catch err; print(typeof(err).name.name, " ") end
    println(name, ": user code run: ", unique(LOG))
end
for (who, face, t) in (("handle", "a", h), ("harness", "b", sim))
    report("$who, key printed", () -> stage!(t, Key(face) => 1.0))
    report("$who, key with Symbol method", () -> stage!(t, Key2(face) => 1.0))
    report("$who, AbstractString key", () -> stage!(t, StrKey(face) => 1.0))
    report("$who, user value, mismatch", () -> stage!(t, face => Val0(1.0)))
    report("$who, user value off the claim", () -> stage!(t, "zz" => Val0(1.0)))
    report("$who, claimed", () -> stage!(t, (who == "handle" ? "b" : "a") => Val0(1.0)))
end
