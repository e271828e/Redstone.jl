# Which of `_reconstruct_expr`'s four arms a constructor check can ask at, and
# whether `hasmethod(P, Tuple{argtypes...})` witnesses the call the walk emits.
# For each type: the witness, and the walk's own call through `reconstruct`.
module W01
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: reconstruct, nleaves, leaf_types, _leaf_values, _atom, retype, ProbeDual,
    mutable_position

# What the walk's call at node `P` takes: the elements at a static array, the
# fields elsewhere.
argtypes(::Type{P}) where {P} = P <: StaticArray ? ntuple(_ -> eltype(P), length(P)) : fieldtypes(P)
witness(::Type{P}) where {P} = hasmethod(P, Tuple{argtypes(P)...})
function reached(::Type{P}) where {P}
    ms = methods(P, Tuple{argtypes(P)...})
    isempty(ms) && return "none"
    m = which(P, Tuple{argtypes(P)...})
    string(m.isva ? "vararg " : "", m.sig, " @ ", m.module)
end

function rebuild(::Type{P}, leaves) where {P}
    try
        v = reconstruct(P, Any[leaves...], 0)
        "builds: " * repr(v)
    catch err
        "throws " * string(typeof(err)) * ": " * first(sprint(showerror, err), 160)
    end
end

function row(label, ::Type{P}, leaves = Any[one(L) for L in leaf_types(P)]) where {P}
    println("\n--- ", label, "  ", P)
    println("  arm: ", P <: StaticArray ? "static array" : _atom(P) ? "atom" :
                       P <: Tuple ? "Tuple literal" : P <: NamedTuple ? "NamedTuple(tuple)" :
                       "struct, positional")
    println("  hasmethod witness: ", witness(P))
    println("  method reached:    ", reached(P))
    println("  mutable_position:  ", mutable_position(P))
    # Running the walk's call can overflow the stack inside a function: guard by
    # the method reached rather than run a recursing vararg method blind.
    println("  walk's call:       ", rebuild(P, leaves))
end

# --- struct arm
struct Q4
    w::Float64; x::Float64; y::Float64; z::Float64
    Q4() = new(1.0, 0.0, 0.0, 0.0)
end
struct WR{T}
    v::T
    function WR(v::T) where {T}
        0 <= v <= 1 || throw(ArgumentError("WR out of range: $v"))
        new{T}(v)
    end
end
struct WithChar
    a::Float64
    c::Char
end
struct Plain{T}
    a::T
    b::T
end
row("struct with only T()", Q4)
row("constructor on the name alone, Float64", WR{Float64}, Any[0.5])
row("constructor on the name alone, Dual", WR{ProbeDual}, Any[ProbeDual(0.5)])
row("plain parametric, Float64", Plain{Float64})
row("plain parametric, Dual", Plain{ProbeDual}, Any[ProbeDual(1.0), ProbeDual(2.0)])
row("complex", ComplexF64)
row("Char field", WithChar, Any[1.0])
println("\nChar alone: _atom=", _atom(Char), " nleaves=", nleaves(Char), " isprimitivetype=",
        isprimitivetype(Char), " hasmethod(Char, Tuple{})=", hasmethod(Char, Tuple{}))
println("Nothing: hasmethod(Nothing, Tuple{})=", hasmethod(Nothing, Tuple{}),
        " Nothing()=", try repr(Nothing()) catch err; typeof(err) end)
row("NamedTuple holding nothing", @NamedTuple{a::Float64, n::Nothing}, Any[1.0])
struct Empty end
row("Tuple holding an empty struct", Tuple{Float64,Empty}, Any[1.0])

# --- Tuple and NamedTuple arms
row("Tuple", Tuple{Float64,Int})
row("NamedTuple", @NamedTuple{a::Float64, g::Int})
println("\nTuple witness: hasmethod(Tuple{Float64,Int}, Tuple{Float64,Int}) = ",
        hasmethod(Tuple{Float64,Int}, Tuple{Float64,Int}))
println("NamedTuple witness at its one-tuple call: ",
        hasmethod(@NamedTuple{a::Float64}, Tuple{Tuple{Float64}}))

# --- static-array arm
row("SVector", SVector{3,Float64})
row("SMatrix", SMatrix{2,2,Float64,4})
row("SVector of Dual", SVector{2,ProbeDual}, Any[ProbeDual(1.0), ProbeDual(2.0)])
row("SHermitianCompact", SHermitianCompact{2,Float64,3})
struct Point3 <: FieldVector{3,Float64}
    x::Float64; y::Float64; z::Float64
end
row("FieldVector, default constructor", Point3)
struct Spin3{T} <: FieldVector{3,T}
    x::T; y::T; z::T
end
row("parametric FieldVector, Dual", Spin3{ProbeDual}, Any[ProbeDual(1.0), ProbeDual(2.0), ProbeDual(3.0)])
println("\nSizedVector immutable storage: ", isbitstype(SizedVector{2,Float64,SVector{2,Float64}}))
row("SizedVector over an SVector", SizedVector{2,Float64,SVector{2,Float64}})
row("SizedVector over a Vector", SizedVector{2,Float64,Vector{Float64}})

# A FieldVector whose only constructor takes no arguments: the call the walk
# emits finds no method of the author's, so only StaticArrays' own reach it.
struct Unit3 <: FieldVector{3,Float64}
    x::Float64; y::Float64; z::Float64
    Unit3() = new(1.0, 0.0, 0.0)
end
println("\n--- FieldVector with only T()  Unit3")
println("  hasmethod witness: ", witness(Unit3))
println("  method reached:    ", reached(Unit3))
println("  the walk's call is run in a child process (it may overflow):")
script = """
using StaticArrays
struct Unit3 <: FieldVector{3,Float64}
    x::Float64; y::Float64; z::Float64
    Unit3() = new(1.0, 0.0, 0.0)
end
f(a, b, c) = try Unit3(a, b, c) catch err; err end
r = f(1.0, 2.0, 3.0)
println("    child: ", r isa Exception ? typeof(r) : r)
"""
cmd = `$(Base.julia_cmd()) --startup-file=no --project=$(dirname(WT))/test -e $script`
run(ignorestatus(pipeline(cmd; stderr = stdout)))
end
