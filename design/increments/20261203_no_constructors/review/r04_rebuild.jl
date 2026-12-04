# The rebuild without a constructor (record §21, "The rebuild"): structs the
# tests do not hold, as a port's cell, at Float64 and at a Dual: the value read
# back, the allocation of a gather and its inferred type.
module R04
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _compile_reads, gather_reads, gather_cell, _port_type, retype, _embed, _opaque
using LinearAlgebra

struct FewerArgs{T}
    a::T
    b::T
    FewerArgs(x::T) where {T} = new{T}(x, 2x)
end
struct WithNothing{T}
    x::T
    n::Nothing
    m::Missing
end
struct WithUnion
    x::Float64
    u::Union{Nothing,Float64}
end
struct NoField end
struct HasNoField{T}
    x::T
    e::NoField
end
struct TupleField{T}
    t::Tuple{T,Int}
    nt::@NamedTuple{a::T, b::T}
end
struct P2{T}
    x::T
    y::T
    P2{T}(x, y) where {T} = (x < 0 ? throw(ArgumentError("neg")) : new{T}(x, y))
end
struct FM <: FieldMatrix{2,2,Float64}
    a::Float64
    b::Float64
    c::Float64
    d::Float64
    FM() = new(1, 0, 0, 1)
end
struct Inner{T}
    q::SVector{2,T}
    k::Int
end
struct Outer{T}
    inner::Inner{T}
    s::SMatrix{2,2,T,4}
    flag::Bool
end

cases = Any[
    FewerArgs(1.5),
    WithNothing(1.5, nothing, missing),
    WithUnion(1.5, 2.5),
    HasNoField(1.5, NoField()),
    TupleField((1.5, 3), (a = 2.5, b = -1.0)),
    SMatrix{2,2}(1.0, 2.0, 3.0, 4.0),
    SVector(P2{Float64}(1.0, 2.0), P2{Float64}(3.0, 4.0)),
    Diagonal(SVector(1.0, 2.0, 3.0)),
    FM(),
    Outer(Inner(SVector(1.0, -2.0), 7), SMatrix{2,2}(1.0, 2.0, 3.0, 4.0), true),
]

struct Src{P} <: AbstractComponent end
const VALUES = Dict{Any,Any}()
x_init(::Src) = nothing
y_types(::Src{P}) where {P} = (p = P,)
y_state(::Src{P}, (; t)) where {P} = (p = VALUES[P],)
struct Sink{P} <: AbstractComponent end
x_init(::Sink) = (x = 0.0,)
u_types(::Sink{P}) where {P} = (p = P,)
y_types(::Sink) = (s = Float64,)
y_state(::Sink, (; x)) = (s = x.x,)
x_deriv(::Sink, (; x, u)) = (x = -x.x,)

for v in cases
    P = typeof(v)
    VALUES[P] = v
    W = retype(LinearizeDual, P)
    println("\n--- ", P, ": nleaves ", nleaves(P), ", opaque ", _opaque(P), ", walks to ", W === P ? "itself" : W)
    try
        b = build(Group((; a = Src{P}(), c = Sink{P}()); local_wires = ("a/p" => "c/p",));
                  activations = (Float64, ProbeDual, LinearizeDual))
        println("  built at three activations")
        for T in (Float64, LinearizeDual)
            m = Model(Deployment(b; Δt_frame = 1//10), T)
            init!(m)
            addr = m.exec.act.layout.addr[("a", :p)]
            got = gather_cell(m.exec.store, addr)
            f(s, a) = gather_cell(s, a)
            f(m.exec.store, addr)
            alloc = @allocated f(m.exec.store, addr)
            rt = only(Base.return_types(gather_cell, (typeof(m.exec.store), typeof(addr))))
            same = T === Float64 ? got === v : got == _embed(W, v, T)
            println("  ", T === Float64 ? "Float64" : "LinearizeDual", ": read back ", same ? "the value" : repr(got),
                    ", type ", typeof(got) === _port_type(addr), ", alloc ", alloc, " B, inferred ", rt === _port_type(addr))
        end
    catch err
        println("  ", typeof(err), ": ", first(sprint(showerror, err), 300))
    end
end
end
