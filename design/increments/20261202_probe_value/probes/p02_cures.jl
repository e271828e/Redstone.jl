# Two more refusals at HEAD, then the candidate cures as methods added from
# outside the package, so nothing in the snapshot is edited.
using Redstone, StaticArrays, Dates, Unitful
import Redstone: AbstractComponent, Group, build, x_init, u_types, y_types, y_feedthrough,
                 probe_value, DiagnosticError, diagnostics, message, ProbeDual, retype_value

struct Reader{P} <: AbstractComponent end
x_init(::Reader) = nothing
u_types(::Reader{P}) where {P} = (q = P,)
y_types(::Reader) = (s = Float64,)
y_feedthrough(::Reader, (; u)) = (s = 1.0,)

@enum Gear up down

function attempt(label, P; activations = ())
    outcome = try
        build(Group((; c = Reader{P}()); input_wires = ("in" => "c/q",)); activations)
        "builds"
    catch err
        if err isa DiagnosticError
            join(("$(nameof(typeof(d))): $(message(d))" for d in diagnostics(err)), " | ")
        else
            "RAW $(typeof(err)): " * first(split(sprint(showerror, err), '\n'))
        end
    end
    println(rpad(label, 44), " => ", outcome)
end

# A clamped `Real` whose range excludes zero, with a zero-argument constructor.
struct Band <: Real
    v::Float64
    Band(v::Real) = 1 ≤ v ≤ 2 ? new(v) : throw(ArgumentError("Band takes 1 to 2, got $v"))
end
Band() = Band(1.5)

# An override that returns a value of another type.
struct Wrapped
    v::Float64
end
probe_value(::Type{Wrapped}) = 0.5

# The same clamp as a struct, no default: its constructor refuses zero.
struct BandStruct
    v::Float64
    BandStruct(v) = 1 ≤ v ≤ 2 ? new(v) : throw(ArgumentError("BandStruct takes 1 to 2, got $v"))
end

struct Plain
    a::Float64
    g::Gear
end

struct WithDefault
    a::Float64
    g::Gear
end
WithDefault() = WithDefault(0.5, down)

struct Overridden
    a::Float64
end
probe_value(::Type{Overridden}) = Overridden(1.0)

Meters = typeof(1.0u"m")

println("--- at HEAD")
attempt("Band <: Real, P() defined", Band)
attempt("Wrapped, override of wrong type", Wrapped)
attempt("Quantity{Float64} in m", Meters)

cases = [
    "Tuple{Float64,Float64}" => Tuple{Float64,Float64},
    "NamedTuple a::Float64 g::Gear" => @NamedTuple{a::Float64, g::Gear},
    "ComplexF64" => ComplexF64,
    "Quantity{Float64} in m" => Meters,
    "SVector{2,Gear}" => SVector{2,Gear},
    "SVector{2,NamedTuple}" => SVector{2,@NamedTuple{a::Float64}},
    "SVector{2,WithDefault}" => SVector{2,WithDefault},
    "SVector{2,Overridden}" => SVector{2,Overridden},
    "SVector{2,Meters}" => SVector{2,Meters},
    "Tuple{Float64,Overridden}" => Tuple{Float64,Overridden},
    "NamedTuple a::Float64 p::Plain" => @NamedTuple{a::Float64, p::Plain},
    "Plain" => Plain,
    "WithDefault" => WithDefault,
    "BandStruct" => BandStruct,
    "Pair{Float64,Float64}" => Pair{Float64,Float64},
    "DateTime" => DateTime,
    "UnitRange{Int}" => UnitRange{Int},
]

function sweep(title)
    println("--- ", title)
    for (label, P) in cases
        attempt(label, P; activations = (Float64, ProbeDual))
    end
end

# Cure A, the item's: one arm per kind, a struct left at `P()`.
probe_value(::Type{T}) where {T<:Number} = zero(T)
probe_value(::Type{P}) where {P<:StaticArray} = P(ntuple(_ -> probe_value(eltype(P)), length(P)))
probe_value(::Type{P}) where {P<:Tuple} = map(probe_value, fieldtypes(P))
probe_value(::Type{P}) where {P<:NamedTuple} = P(map(probe_value, fieldtypes(P)))
sweep("cure A: the item's arms")
println("values: ", probe_value(SVector{2,WithDefault}), "  ", probe_value(Tuple{Float64,Overridden}),
        "  ", probe_value(Meters), "  ", probe_value(ComplexF64))

# The lift a nominal-only synthesis would take, on cure A's values.
println("--- retype_value on each nominal value")
for (label, P) in cases
    outcome = try
        v = probe_value(P)
        string(typeof(retype_value(ProbeDual, v)) === Redstone.retype(ProbeDual, P))
    catch err
        "n/a: $(typeof(err))"
    end
    println(rpad(label, 44), " => lifts to the walked type: ", outcome)
end

# Cure B: the walk's own arms. A composite with no `P()` takes its parts'.
Base.delete_method(which(probe_value, Tuple{Type{ComplexF64}}))
Base.delete_method(which(probe_value, Tuple{Type{Tuple{Float64}}}))
Base.delete_method(which(probe_value, Tuple{Type{@NamedTuple{a::Float64}}}))
function Redstone.probe_value(::Type{P}) where {P}
    hasmethod(P, Tuple{}) && return P()
    parts = map(probe_value, fieldtypes(P))
    P <: Tuple ? parts : P <: NamedTuple ? P(parts) : P(parts...)
end
sweep("cure B: one fallback, P() else the parts")
