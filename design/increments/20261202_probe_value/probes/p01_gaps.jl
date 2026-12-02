# Measures which root-input types the synthesis chain refuses, at HEAD.
using Redstone, StaticArrays, Dates
import Redstone: AbstractComponent, Group, build, x_init, u_types, y_types, y_feedthrough,
                 probe_value, DiagnosticError, diagnostics, message, ProbeDual

struct Reader{P} <: AbstractComponent end
x_init(::Reader) = nothing
u_types(::Reader{P}) where {P} = (q = P,)
y_types(::Reader) = (s = Float64,)
y_feedthrough(::Reader, (; u)) = (s = 1.0,)

@enum Gear up down

# A struct with a zero-argument constructor.
struct WithDefault
    a::Float64
    g::Gear
end
WithDefault() = WithDefault(0.0, up)

# A struct with nothing.
struct Plain
    a::Float64
    g::Gear
end

# A partial `@kwdef`: `P()` exists as a method and throws `UndefKeywordError`.
Base.@kwdef struct PartialKw
    a::Float64 = 0.0
    g::Gear
end

# A zero-argument constructor whose body has a bug of its own.
struct BuggyDefault
    a::Float64
end
BuggyDefault() = BuggyDefault(sqrt("one"))

# An override written at the type the diagnostic names, `Float64` alone.
struct Ranged{T}
    v::T
end
probe_value(::Type{Ranged{Float64}}) = Ranged(0.5)

# A zero-argument constructor written at `Float64` alone.
struct Clamped{T}
    v::T
end
Clamped{Float64}() = Clamped(0.5)

# A parametric `@kwdef`.
Base.@kwdef struct KwPar{T}
    v::T = 0.5
end

# A user `Real` with a zero-argument constructor and no `zero`.
struct Unit01 <: Real
    v::Float64
end
Unit01() = Unit01(0.5)

# A struct with an override, inside a static array and inside a tuple.
struct Overridden
    a::Float64
end
probe_value(::Type{Overridden}) = Overridden(1.0)

# A struct with a small-union field.
struct MaybeField
    a::Union{Float64,Nothing}
end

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
    println(rpad(label, 46), " => ", outcome)
end

println("--- the item's three kinds")
attempt("Tuple{Float64,Float64}", Tuple{Float64,Float64})
attempt("NamedTuple a::Float64 g::Gear", @NamedTuple{a::Float64, g::Gear})
attempt("ComplexF64", ComplexF64)
attempt("SVector{2,Gear}", SVector{2,Gear})
attempt("SVector{2,NamedTuple}", SVector{2,@NamedTuple{a::Float64}})
attempt("SVector{2,WithDefault}", SVector{2,WithDefault})
attempt("SVector{2,Overridden}", SVector{2,Overridden})

println("--- controls")
attempt("Float64", Float64)
attempt("SVector{3,Float64}", SVector{3,Float64})
attempt("SVector{2,ComplexF64}", SVector{2,ComplexF64})
attempt("SVector{2,SVector{2,Float64}}", SVector{2,SVector{2,Float64}})
attempt("WithDefault", WithDefault)
attempt("Plain", Plain)
attempt("Rational{Int}", Rational{Int})

println("--- structs the model's author does not own")
attempt("Pair{Float64,Float64}", Pair{Float64,Float64})
attempt("UnitRange{Int}", UnitRange{Int})
attempt("Some{Float64}", Some{Float64})
attempt("CartesianIndex{2}", CartesianIndex{2})
attempt("DateTime", DateTime)
attempt("Millisecond", Millisecond)

println("--- nesting: which type the diagnostic names")
attempt("NamedTuple a::Float64 p::Plain", @NamedTuple{a::Float64, p::Plain})
attempt("Tuple{Float64,Overridden}", Tuple{Float64,Overridden})

println("--- a zero-argument constructor that throws")
attempt("PartialKw", PartialKw)
attempt("BuggyDefault", BuggyDefault)

println("--- a user Real with P() and no zero")
attempt("Unit01", Unit01)

println("--- the Dual activation")
attempt("Ranged{Float64}, nominal", Ranged{Float64})
attempt("Ranged{Float64}, with ProbeDual", Ranged{Float64}; activations = (Float64, ProbeDual))
attempt("Clamped{Float64}, nominal", Clamped{Float64})
attempt("Clamped{Float64}, with ProbeDual", Clamped{Float64}; activations = (Float64, ProbeDual))
attempt("KwPar{Float64}, with ProbeDual", KwPar{Float64}; activations = (Float64, ProbeDual))
attempt("WithDefault, with ProbeDual", WithDefault; activations = (Float64, ProbeDual))

println("--- asides on the walk")
attempt("SizedVector{3,Float64}", SizedVector{3,Float64,Vector{Float64}})
attempt("MaybeField", MaybeField)
attempt("Char", Char)
