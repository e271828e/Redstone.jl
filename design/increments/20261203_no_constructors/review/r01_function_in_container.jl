# A function type is one opaque leaf (D-507). Inside a tuple, a NamedTuple or a
# struct port, beside a Float64 the stage returns as a literal, the probe's
# `_embed` at a Dual activation reads the leaves with `_leaf_values`, which
# opens any isbits value, a closure or a callable struct included.
module R01
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque, _embed, _leaf_values, retype

struct Gain <: Function
    k::Float64
end
(g::Gain)(x) = g.k * x
struct Holder{F,T}
    f::F
    v::T
end

for (label, P, value) in (
        ("Tuple{Gain,Float64}", Tuple{Gain,Float64}, (Gain(2.0), 1.0)),
        ("NamedTuple (g=Gain, v=Float64)", @NamedTuple{g::Gain, v::Float64}, (g = Gain(2.0), v = 1.0)),
        ("Holder{Gain,Float64}", Holder{Gain,Float64}, Holder(Gain(2.0), 1.0)))
    println("\n--- ", label, ": opaque(Gain) ", _opaque(Gain), ", leaf_types ", leaf_types(P))
    println("  _leaf_values: ", collect(_leaf_values(value)))
    for T in (Float64, ProbeDual)
        W = retype(T, P)
        try
            e = _embed(W, value, T)
            println("  _embed at ", T === Float64 ? "Float64" : "ProbeDual", " -> ", typeof(e), " isa W: ", e isa W)
        catch err
            println("  _embed at ", T === Float64 ? "Float64" : "ProbeDual", " threw ", typeof(err), ": ", first(sprint(showerror, err), 160))
        end
    end
end

# Through the real build: a stateless source returning the tuple, a consumer calling it.
struct GSource{P} <: AbstractComponent end
x_init(::GSource) = nothing
y_types(::GSource{P}) where {P} = (p = P,)
y_state(::GSource{Tuple{Gain,Float64}}, (; t)) = (p = (Gain(2.0), 1.0),)
y_state(::GSource{Holder{Gain,Float64}}, (; t)) = (p = Holder(Gain(2.0), 1.0),)
struct GUser{P} <: AbstractComponent end
x_init(::GUser) = (x = 0.0,)
u_types(::GUser{P}) where {P} = (p = P,)
y_types(::GUser) = (s = Float64,)
y_state(::GUser, (; x)) = (s = x.x,)
x_deriv(::GUser{Tuple{Gain,Float64}}, (; x, u)) = (x = u.p[1](u.p[2]) - x.x,)
x_deriv(::GUser{Holder{Gain,Float64}}, (; x, u)) = (x = u.p.f(u.p.v) - x.x,)
for P in (Tuple{Gain,Float64}, Holder{Gain,Float64})
    println("\n--- build ", P)
    model = Group((; a = GSource{P}(), b = GUser{P}()); local_wires = ("a/p" => "b/p",))
    for acts in ((Float64,), (Float64, ProbeDual), (Float64, LinearizeDual))
        try
            build(model; activations = acts)
            println("  activations ", acts, ": built")
        catch err
            println("  activations ", acts, ": ", typeof(err), ": ", first(sprint(showerror, err), 300))
        end
    end
    try
        sim = Simulation(model; Δt_frame = 1//10); init!(sim); step!(sim; t_plus = 0.2)
        lin = linearize(sim, taps(x = (x = get_state("b", :x),), y = (s = get_output("b", :s),)))
        println("  linearize A = ", lin.A)
    catch err
        println("  sim/linearize: ", typeof(err), ": ", first(sprint(showerror, err), 300))
    end
end
end
