# The prototype's chain over p01's and p02's kinds, each built at (Float64, ProbeDual).
using Redstone, StaticArrays, Dates
import Redstone: AbstractComponent, Group, build, x_init, u_types, y_types, y_feedthrough,
                 probe_value, DiagnosticError, diagnostics, message, ProbeDual, activation

struct Reader{P} <: AbstractComponent end
x_init(::Reader) = nothing
u_types(::Reader{P}) where {P} = (q = P,)
y_types(::Reader) = (s = Float64,)
y_feedthrough(::Reader, (; u)) = (s = 1.0,)

@enum Gear up down
struct WithDefault; a::Float64; g::Gear; end
WithDefault() = WithDefault(0.5, down)
struct Plain; a::Float64; g::Gear; end
Base.@kwdef struct PartialKw; a::Float64 = 0.0; g::Gear; end
struct BuggyDefault; a::Float64; end
BuggyDefault() = BuggyDefault(sqrt("one"))
struct Ranged{T}; v::T; end
probe_value(::Type{Ranged{Float64}}) = Ranged(0.5)
struct Clamped{T}; v::T; end
Clamped{Float64}() = Clamped(0.5)
Base.@kwdef struct KwPar{T}; v::T = 0.5; end
struct Unit01 <: Real; v::Float64; end
Unit01() = Unit01(0.5)
struct Overridden; a::Float64; end
probe_value(::Type{Overridden}) = Overridden(1.0)
struct Band <: Real
    v::Float64
    Band(v::Real) = 1 ≤ v ≤ 2 ? new(v) : throw(ArgumentError("Band takes 1 to 2, got $v"))
end
Band() = Band(1.5)
struct Wrapped; v::Float64; end
probe_value(::Type{Wrapped}) = 0.5
struct BandStruct
    v::Float64
    BandStruct(v) = 1 ≤ v ≤ 2 ? new(v) : throw(ArgumentError("BandStruct takes 1 to 2, got $v"))
end
struct Throwing; a::Float64; end
probe_value(::Type{Throwing}) = error("author bug")

function attempt(label, P)
    outcome = try
        b = build(Group((; c = Reader{P}()); input_wires = ("in" => "c/q",));
                  activations = (Float64, ProbeDual))
        v = last(only(activation(b, ProbeDual).layout.root_inputs))
        v0 = last(only(activation(b, Float64).layout.root_inputs))
        "builds: $(repr(v0)) ; dual type ok = $(typeof(v) === Redstone.retype(ProbeDual, P))"
    catch err
        if err isa DiagnosticError
            join(("$(nameof(typeof(d))): $(replace(message(d), '\n' => " | "))" for d in (err.carried isa Vector ? err.carried : [err.carried])), " || ")
        else
            "RAW $(typeof(err)): " * first(split(sprint(showerror, err), '\n'))
        end
    end
    println(rpad(label, 34), " => ", outcome)
end

for (label, P) in [
    "Tuple{Float64,Float64}" => Tuple{Float64,Float64},
    "NamedTuple a g" => @NamedTuple{a::Float64, g::Gear},
    "ComplexF64" => ComplexF64,
    "SVector{2,Gear}" => SVector{2,Gear},
    "SVector{2,NamedTuple}" => SVector{2,@NamedTuple{a::Float64}},
    "SVector{2,WithDefault}" => SVector{2,WithDefault},
    "SVector{2,Overridden}" => SVector{2,Overridden},
    "Tuple{Float64,Overridden}" => Tuple{Float64,Overridden},
    "NamedTuple a p::Plain" => @NamedTuple{a::Float64, p::Plain},
    "Plain" => Plain,
    "WithDefault" => WithDefault,
    "Float64" => Float64,
    "SVector{3,Float64}" => SVector{3,Float64},
    "Rational{Int}" => Rational{Int},
    "Bool" => Bool,
    "Pair{Float64,Float64}" => Pair{Float64,Float64},
    "UnitRange{Int}" => UnitRange{Int},
    "Some{Float64}" => Some{Float64},
    "CartesianIndex{2}" => CartesianIndex{2},
    "DateTime" => DateTime,
    "Millisecond" => Millisecond,
    "PartialKw" => PartialKw,
    "BuggyDefault" => BuggyDefault,
    "Unit01" => Unit01,
    "Ranged{Float64}" => Ranged{Float64},
    "Clamped{Float64}" => Clamped{Float64},
    "KwPar{Float64}" => KwPar{Float64},
    "Band" => Band,
    "Wrapped" => Wrapped,
    "BandStruct" => BandStruct,
    "NamedTuple a b::BandStruct" => @NamedTuple{a::Float64, b::BandStruct},
    "SVector{2,Band}" => SVector{2,Band},
    "Tuple{Float64,Wrapped}" => Tuple{Float64,Wrapped},
    "Throwing" => Throwing,
    "SVector{2,Throwing}" => SVector{2,Throwing},
]
    attempt(label, P)
end
println("--- at the REPL")
for P in (Plain, BandStruct, PartialKw)
    try
        println(probe_value(P))
    catch err
        println(typeof(err), ": ", replace(sprint(showerror, err), '\n' => " | "))
    end
end
