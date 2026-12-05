# P09 (delta of 8c65300a, F2): was P04; each shape of `_fixed_part`'s payload, the pinned meet at a fixed leaf,
# and each `:unseedable` clause at its raiser, flat and at a mount.
module P09
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone: probe_value

struct Inner2; a::Float64; b::Float64; end
struct Outer2{T}; p::Inner2; q::T; end
struct Outer3{T}; o::Outer2{T}; r::T; end
struct WithArr{T}; arr::SVector{2,Inner2}; t::T; end
struct WithFixedVec{T}; v::SVector{2,Float64}; t::T; end
struct WithTup{T}; t::Tuple{T,Float64}; u::T; end
struct WithNT{T}; nt::NamedTuple{(:a, :b),Tuple{T,Float64}}; u::T; end
struct Plain; a::Float64; b::Float64; end
struct TwoPar{T,S}; a::T; b::S; end

struct WithArrTup{T}; v::SVector{2,Tuple{T,Float64}}; u::T; end
struct Bn{T}; t::Tuple{T,Float64}; w::T; end
struct An{T}; b::Bn{T}; z::T; end
struct Cx{T}; x::Tuple{T,NamedTuple{(:a, :b),Tuple{T,Float64}}}; end
probe_value(::Type{Inner2}) = Inner2(0.0, 0.0)
const RootTup = Tuple{Float64,Inner2}
const RootNT = @NamedTuple{p::Inner2, q::Float64}
const RootTupF = Tuple{Float64,Float64}

for P in (Outer2{Float64}, Outer3{Float64}, WithArr{Float64}, WithFixedVec{Float64}, WithTup{Float64},
          WithNT{Float64}, Plain, WithArrTup{Float64}, An{Float64}, Cx{Float64}, TwoPar{Float64,Float64})
    @eval probe_value(::Type{$P}) = Redstone.reconstruct($P, zeros(Redstone.nleaves($P)), 0)
end
struct Taker{P} <: AbstractComponent end
x_init(::Taker) = (q = 0.0,)
u_types(::Taker{P}) where {P} = (h = P,)
y_types(::Taker) = (q = Float64,)
y_state(::Taker, (; x)) = (q = x.q,)
x_deriv(::Taker, (; x, u)) = (q = -x.q,)
struct PinTaker{P} <: AbstractComponent end
x_init(::PinTaker) = (q = 0.0,)
u_types(::PinTaker{P}) where {P} = (h = Pinned{P},)
y_types(::PinTaker) = (q = Float64,)
y_state(::PinTaker, (; x)) = (q = x.q,)
x_deriv(::PinTaker, (; x, u)) = (q = -x.q,)

function show_refusal(tag, sim, leaf; pre = identity)
    err = try
        linearize(sim, pre(taps(x = (q = get_state("c", :q),), u = (t = get_input_face(leaf),)))); nothing
    catch e; e end
    if err === nothing
        println(rpad(tag, 44), "ACCEPTED")
    elseif err isa DiagnosticError
        d = only(diagnostics(err))
        println(rpad(tag, 44), typeof(d).name.name, " ", d.reason, " field=", d.field, " step=", repr(d.step),
                " declared=", d.declared, " pinning=", d.pinning, " mount=", repr(d.mount))
        println("     ", message(d))
    else
        println(rpad(tag, 44), "CRASH ", sprint(showerror, err))
    end
end

val(P) = P === RootTup ? (1.0, Inner2(2.0, 3.0)) : P === RootNT ? (p = Inner2(1.0, 2.0), q = 3.0) : P === RootTupF ? (1.0, 2.0) : Redstone.reconstruct(P, collect(1.0:Redstone.nleaves(P)), 0)
cases = [(WithTup{Float64}, "in.t[2]", "tuple element fixed"),
         (WithNT{Float64}, "in.nt.b", "NamedTuple field fixed"),
         (Outer3{Float64}, "in.o.p.b", "middle (depth 2)"),
         (WithArrTup{Float64}, "in.v[1][2]", "SArray of tuples"),
         (WithArrTup{Float64}, "in.v[2][1]", "SArray of tuples, following (control)"),
         (An{Float64}, "in.b.t[2]", "nested struct holding a tuple"),
         (Cx{Float64}, "in.x[2].b", "NamedTuple in tuple in struct"),
         (RootTup, "in[2].a", "root input is a tuple"),
         (RootNT, "in.p.b", "root input is a NamedTuple"),
         (RootTupF, "in[2]", "root tuple of Float64 (control)"),
         (Outer2{Float64}, "in.p.a", "middle (top-level field fixed)"),
         (Outer3{Float64}, "in.o.q", "follows (control)"),
         (WithArr{Float64}, "in.arr[2].a", "SArray of fixed structs"),
         (WithFixedVec{Float64}, "in.v[1]", "fixed SVector field"),
         (WithTup{Float64}, "in.t[1]", "tuple element follows (control)"),
         (Plain, "in.a", "whole root input keeps type"),
         (TwoPar{Float64,Float64}, "in.b", "two parameters (control)")]
for (P, leaf, tag) in cases
    sim = Simulation(fed(Taker{P}(), :h); Δt_frame = 1//10)
    init!(sim, set(u = (in = val(P),)))
    show_refusal(tag, sim, leaf)
end
println("== pinned, tapped at a fixed leaf and at a following leaf")
for (P, leaf) in ((Outer2{Float64}, "in.p.a"), (Outer2{Float64}, "in.q"), (Plain, "in.a"), (WithTup{Float64}, "in.t[2]"))
    sim = Simulation(fed(PinTaker{P}(), :h); Δt_frame = 1//10)
    init!(sim, set(u = (in = val(P),)))
    show_refusal("pinned $(nameof(P)) $leaf", sim, leaf)
end
println("== at a mount")
for (P, leaf) in ((Outer2{Float64}, "in.p.a"), (Plain, "in.b"), (WithTup{Float64}, "in.t[2]"), (WithArrTup{Float64}, "in.v[1][2]"), (An{Float64}, "in.b.t[2]"))
    sim = Simulation(Group((; g = fed(Taker{P}(), :h)); input_wires = ("in" => "g/in",)); Δt_frame = 1//10)
    init!(sim, set(u = (in = val(P),)))
    show_refusal("mounted $(nameof(P)) $leaf", sim, leaf; pre = t -> at("g", taps(x = (q = get_state("c", :q),), u = (t = get_input_face(leaf),))))
end
println("== Float32 leaf, x-list Float32-free")
struct F32{T}; a::T; s::Float32; end
probe_value(::Type{F32{Float64}}) = F32(0.0, 0.0f0)
sim = Simulation(fed(Taker{F32{Float64}}(), :h); Δt_frame = 1//10)
init!(sim, set(u = (in = F32(1.0, 2.0f0),)))
show_refusal("Float32 leaf", sim, "in.s")
end
