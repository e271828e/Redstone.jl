# A function type is one opaque leaf whatever it captures (record §21, "The
# function type"): a closure of each capture, a named callable that subtypes
# `Function` and one that does not, a plain function, at a port (unpinned and
# pinned) at both activations, at a root input, and the descriptor's marker.
module R07
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque, descriptor, message

struct GainF <: Function
    k::Float64
end
(g::GainF)(x) = g.k * x
struct GainS            # callable, not a Function: a struct the walk opens
    k::Float64
end
(g::GainS)(x) = g.k * x
const CL_F = let k = 2.0; x -> k * x end
const CL_S = let k = "2"; x -> parse(Float64, k) * x end
const CL_N = x -> 2x
const FNS = Dict{Any,Any}(typeof(CL_F) => CL_F, typeof(CL_S) => CL_S, typeof(CL_N) => CL_N,
                          GainF => GainF(2.0), GainS => GainS(2.0), typeof(sin) => sin)

struct Emit{P} <: AbstractComponent end
x_init(::Emit) = nothing
y_types(::Emit{P}) where {P} = (f = P,)
y_state(::Emit{P}, (; t)) where {P} = (f = FNS[P <: Pinned ? P.parameters[1] : P],)
struct Call{P} <: AbstractComponent end
x_init(::Call) = (x = 0.0,)
u_types(::Call{P}) where {P} = (f = P,)
y_types(::Call) = (s = Float64,)
y_state(::Call, (; x)) = (s = x.x,)
x_deriv(::Call, (; x, u)) = (x = u.f(1.0) - x.x,)

errline(err) = err isa DiagnosticError ?
    join([string(nameof(typeof(d)), d isa IllegalPortType ? (d.reason,) : "", ": ", first(message(d), 160))
          for d in (err.carried isa Vector ? diagnostics(err) : [err.carried])], " | ") :
    string("RAW ", typeof(err), ": ", first(sprint(showerror, err), 160))

for F in keys(FNS)
    println("\n--- ", F, ": isbits ", isbitstype(F), ", opaque ", _opaque(F), ", leaf_types ", leaf_types(F))
    for (label, P) in (("unpinned", F), ("pinned", Pinned{F}))
        model = Group((; a = Emit{P}(), c = Call{P}()); local_wires = ("a/f" => "c/f",))
        for acts in ((Float64,), (Float64, ProbeDual), (Float64, LinearizeDual))
            try
                b = build(model; activations = acts)
                kinds = [f.kind for n in descriptor(b).build.structure.nodes if n.path == "a" for f in n.outputs]
                println("  ", label, " ", length(acts) == 1 ? "Float64" : string(nameof(acts[2].parameters[1])), ": built, marker ", only(kinds))
            catch err
                println("  ", label, " ", length(acts) == 1 ? "Float64" : string(nameof(acts[2].parameters[1])), ": ", errline(err))
            end
        end
        if label == "pinned"
            try
                sim = Simulation(model; Δt_frame = 1//10); init!(sim); step!(sim; t_plus = 2//10)
                lin = linearize(sim, taps(x = (x = get_state("c", :x),)))
                println("  pinned run+linearize: s = ", signal(sim, "c", :s), ", A = ", lin.A)
            catch err
                println("  pinned run+linearize: ", errline(err))
            end
        end
    end
    try
        build(fed(Call{F}(), :f))
        println("  root: built")
    catch err
        println("  root: ", errline(err))
    end
end
end
