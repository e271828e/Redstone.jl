# The chain's methods at the root and at depth (record §21, "The chain"): what
# each root input type synthesizes at Float64 and ProbeDual, or the diagnostic.
module R03
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: probe_value, message

struct Eats{P} <: AbstractComponent end
x_init(::Eats) = nothing
u_types(::Eats{P}) where {P} = (q = P,)
y_types(::Eats) = (s = Float64,)
y_feedthrough(::Eats, _) = (s = 1.0,)

# A number with no `zero` and no constructor from an Int.
struct NoZero <: Real
    v::Float64
    NoZero(v::Float64) = new(v)
end
# A number whose `zero` returns another type.
struct ZeroElse <: Real
    v::Float64
end
Base.zero(::Type{ZeroElse}) = 0.0
# A non-real number struct (two fields), valued by Base's zero → convert → constructor.
struct Q2 <: Number
    a::Float64
    b::Float64
end
Q2(x::Real) = Q2(Float64(x), 0.0)
# An enum with no instance.
primitive type Empty <: Enum{Int32} 32 end
Base.instances(::Type{Empty}) = ()
# Methods that return another type, or throw, on an element type.
struct Elem
    v::Float64
end
probe_value(::Type{Elem}) = 1.0
struct Boom
    v::Float64
end
probe_value(::Type{Boom}) = error("boom")
struct Fine
    v::Float64
end
probe_value(::Type{Fine}) = Fine(0.25)

types = Any[Complex{Float64}, Rational{Int}, SVector{2,Complex{Float64}},
            NoZero, SVector{2,NoZero}, Tuple{Float64,NoZero},
            ZeroElse, @NamedTuple{a::Float64, z::ZeroElse},
            Q2, Tuple{Q2,Float64},
            Empty, Tuple{Float64,Empty},
            Tuple{}, @NamedTuple{}, SVector{0,Float64}, Tuple{Float64,Tuple{}},
            Elem, SVector{2,Elem}, Tuple{Float64,Elem},
            Boom, @NamedTuple{a::Float64, b::Boom},
            Fine, SVector{2,Fine}, Tuple{Fine,@NamedTuple{f::Fine, x::Float64}},
            Nothing, Tuple{Float64,Nothing}, Missing,
            Complex{Bool}, Bool]
for P in types
    print(rpad(string(P), 52), " ")
    try
        b = build(fed(Eats{P}(), :q); activations = (Float64, ProbeDual))
        vals = [last(only(activation(b, T).layout.root_inputs)) for T in (Float64, ProbeDual)]
        println("ok: ", repr(vals[1]), " | Dual type ", typeof(vals[2]))
    catch err
        if err isa DiagnosticError
            for d in (err.carried isa Vector ? diagnostics(err) : [err.carried])
                println(nameof(typeof(d)), " ",
                        d isa MissingProbeValue ? (d.reason, d.inner, d.observed) :
                        d isa UserCodeFraming ? (d.fn, d.face, d.inner, typeof(d.cause)) :
                        d isa IllegalPortType ? (d.reason, d.position) : ())
                println("    msg: ", replace(message(d), "\n" => " ⏎ "))
            end
        else
            println("RAW ", typeof(err), ": ", first(sprint(showerror, err), 200))
        end
    end
end
end
