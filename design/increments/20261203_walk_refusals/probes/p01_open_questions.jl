# Probe of the probe value item's three open questions, on master.
using Test
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
const WT = "/Users/miguel/.julia/dev/Redstone.jl/test"
include(joinpath(WT, "imports.jl"))
include(joinpath(WT, "utils.jl"))
include(joinpath(WT, "fixtures.jl"))
import Redstone: message, mutable_position, retype

function show_err(err)
    println("  threw ", typeof(err))
    if err isa DiagnosticError
        ds = err.carried isa Vector ? err.carried : [err.carried]
        for d in ds
            println("  kind ", nameof(typeof(d)))
            println("  MESSAGE: ", message(d))
        end
    else
        println("  ", first(sprint(showerror, err), 400))
    end
end

function attempt(label, f)
    println("\n=== ", label)
    try
        f()
    catch err
        show_err(err)
    end
end

function try_build(label, model; acts = (Float64, ProbeDual))
    attempt(label, () -> begin
        b = build(model; activations = acts)
        for T in acts, (face, v) in activation(b, T).layout.root_inputs
            println("  [$T] $face = ", repr(v))
        end
    end)
end

struct PV{P} <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV{P}) where {P} = (q = P,)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)

# A producer of a `P` and a continuous consumer of it.
struct Src{P} <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src{P}) where {P} = (o = P,)
struct Snk{P} <: AbstractComponent end
x_init(::Snk) = nothing
u_types(::Snk{P}) where {P} = (q = P,)
y_types(::Snk) = (s = Float64,)
y_feedthrough(::Snk, _) = (s = 1.0,)
chain(::Type{P}) where {P} =
    Group((; a = Src{P}(), b = Snk{P}()); local_wires = ("a/o" => "b/q",))

# ---------------------------------------------------------------- X1
println("\n######## X1")
println("hasmethod(Tuple, Tuple{}) = ", hasmethod(Tuple, Tuple{}))
println("hasmethod(NamedTuple, Tuple{}) = ", hasmethod(NamedTuple, Tuple{}))
attempt("NamedTuple()", () -> println("  ", repr(NamedTuple())))
Base.@kwdef struct KW{T}
    a::T = 1.0
end
println("@kwdef parametric: hasmethod(KW{Float64}, Tuple{}) = ", hasmethod(KW{Float64}, Tuple{}))

struct RQ{T}
    w::T; x::T; y::T; z::T
    function RQ{T}(w, x, y, z) where {T}
        n = sqrt(w^2 + x^2 + y^2 + z^2)
        new{T}(w / n, x / n, y / n, z / n)
    end
end
RQ(w::T, x::T, y::T, z::T) where {T} = RQ{T}(w, x, y, z)
RQ() = RQ(1.0, 0.0, 0.0, 0.0)
println("hasmethod(RQ{Float64}, Tuple{}) = ", hasmethod(RQ{Float64}, Tuple{}),
        ", wrapper = ", Base.typename(RQ{Float64}).wrapper,
        ", hasmethod(wrapper, Tuple{}) = ", hasmethod(Base.typename(RQ{Float64}).wrapper, Tuple{}))
try_build("X1: RQ() on the wrapper", fed(PV{RQ{Float64}}(), :q))

# The same type with no default at all.
struct RN{T}
    w::T; x::T
    function RN{T}(w, x) where {T}
        n = sqrt(w^2 + x^2)
        new{T}(w / n, x / n)
    end
end
try_build("X1 residual: normalizing, no T() anywhere", fed(PV{RN{Float64}}(), :q))

# ---------------------------------------------------------------- X2
println("\n######## X2")
struct Q4
    w::Float64; x::Float64; y::Float64; z::Float64
    Q4() = new(1.0, 0.0, 0.0, 0.0)
end
y_feedthrough(::Src{Q4}, _) = (o = Q4(),)
try_build("X2: Q4 as a root input, T() only", fed(PV{Q4}(), :q))
attempt("X2: Q4 root input, run a frame", () -> begin
    sim = Simulation(fed(PV{Q4}(), :q); Δt_frame = 1//10)
    init!(sim)
    step!(sim; t_plus = 0.1)
    println("  ran one frame")
end)
try_build("X2: Q4 as a wired port", chain(Q4))
attempt("X2: Q4 wired port, run a frame", () -> begin
    sim = Simulation(chain(Q4); Δt_frame = 1//10)
    init!(sim)
    step!(sim; t_plus = 0.1)
    println("  ran one frame")
end)

# The inner constructor on the unparameterized name alone: a common idiom.
struct WR{T}
    v::T
    function WR(v::T) where {T}
        0 <= v <= 1 || throw(ArgumentError("WR out of range: $v"))
        new{T}(v)
    end
end
println("\nhasmethod(WR{Float64}, Tuple{Float64}) = ", hasmethod(WR{Float64}, Tuple{Float64}),
        ", hasmethod(WR, Tuple{Float64}) = ", hasmethod(WR, Tuple{Float64}))
try_build("X2: WR, positional constructor on the wrapper alone", fed(PV{WR{Float64}}(), :q))
y_feedthrough(::Src{WR{Float64}}, _) = (o = WR(0.5),)
try_build("X2: WR as a wired port", chain(WR{Float64}))
println("hasmethod check on Q4: ", hasmethod(Q4, Tuple{fieldtypes(Q4)...}),
        "; on RQ{Float64}: ", hasmethod(RQ{Float64}, Tuple{fieldtypes(RQ{Float64})...}),
        "; on Complex{Float64}: ", hasmethod(ComplexF64, Tuple{fieldtypes(ComplexF64)...}))

# ---------------------------------------------------------------- X3
println("\n######## X3")
const SZ = SizedVector{2,Float64,Vector{Float64}}
println("ismutabletype(SZ) = ", ismutabletype(SZ), ", mutable_position(SZ) = ", mutable_position(SZ),
        ", fieldtypes = ", fieldtypes(SZ))
try_build("X3: SizedVector root input, Float64 alone", fed(PV{SZ}(), :q); acts = (Float64,))
attempt("X3: retype(Float64, SZ)", () -> println("  ", retype(Float64, SZ)))
attempt("X3: retype(ProbeDual, SZ)", () -> println("  ", retype(ProbeDual, SZ)))

# A field handle whose parameters are coupled by a bound: an opaque leaf (D-237).
struct Table{T,A<:AbstractVector{T}}
    data::A
end
const TB = Table{Float64,Vector{Float64}}
y_feedthrough(::Src{TB}, _) = (o = Table{Float64,Vector{Float64}}([1.0, 2.0]),)
attempt("X3: retype(ProbeDual, Table{Float64,Vector{Float64}})", () -> println("  ", retype(ProbeDual, TB)))
try_build("X3: coupled-parameter handle as a wired port, Float64 alone", chain(TB); acts = (Float64,))
try_build("X3: coupled-parameter handle as a wired port, both", chain(TB))
