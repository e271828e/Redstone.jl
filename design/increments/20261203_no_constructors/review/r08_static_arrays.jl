# Static arrays (record §21): a SizedMatrix, a SizedVector over an MVector and
# over an SVector, an MVector inside a struct, a FieldVector, an SArray of
# structs: leaves, names, whether each leaf name resolves as a selector and
# reads its leaf, the descriptor's marker, a y tap and a u tap on a FieldVector,
# and the leaf a walk-clause diagnostic names.
module R08
const WT = joinpath(get(ENV, "RS_TREE", "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_review"), "test")
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque, _compile_reads, gather_reads, descriptor, message, unstorable_position, probe_value, retype

struct Pt{T}
    x::T
    y::T
end
struct FV3{T} <: FieldVector{3,T}
    a::T
    b::T
    c::T
end
probe_value(::Type{FV3{Float64}}) = FV3(1.0, 2.0, 3.0)
struct HoldsMV
    v::MVector{2,Float64}
end
@generated mknew(::Type{P}, args...) where {P} = Expr(:new, P, (:(args[$i]) for i in 1:length(args))...)
const VALUES = Dict{Any,Any}(
    SizedMatrix{2,2,Float64,2,Matrix{Float64}} => SizedMatrix{2,2}([1.0 2.0; 3.0 4.0]),
    SizedVector{2,Float64,MVector{2,Float64}} => mknew(SizedVector{2,Float64,MVector{2,Float64}}, MVector(1.0, 2.0)),
    SizedVector{2,Float64,SVector{2,Float64}} => mknew(SizedVector{2,Float64,SVector{2,Float64}}, SVector(1.0, 2.0)),
    HoldsMV => HoldsMV(MVector(1.0, 2.0)),
    FV3{Float64} => FV3(1.0, 2.0, 3.0),
    SVector{2,Pt{Float64}} => SVector(Pt(1.0, 2.0), Pt(3.0, 4.0)),
    SMatrix{2,2,Pt{Float64},4} => SMatrix{2,2}(Pt(1.0, 2.0), Pt(3.0, 4.0), Pt(5.0, 6.0), Pt(7.0, 8.0)),
)
struct Src{P} <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src{P}) where {P} = (p = P,)
y_state(::Src{P}, (; t)) where {P} = (p = VALUES[P <: Pinned ? P.parameters[1] : P],)
struct Eat{P} <: AbstractComponent end
x_init(::Eat) = (x = 0.0,)
u_types(::Eat{P}) where {P} = (q = P,)
y_types(::Eat) = (s = Float64,)
y_state(::Eat, (; x)) = (s = x.x,)
x_deriv(::Eat, (; x, u)) = (x = -x.x,)

errline(err) = err isa DiagnosticError ?
    join([string(nameof(typeof(d)), hasproperty(d, :reason) ? (d.reason,) : "", ": ", first(message(d), get(ENV, "FULL", "") == "" ? 200 : 2000))
          for d in (err.carried isa Vector ? diagnostics(err) : [err.carried])], " | ") :
    string("RAW ", typeof(err), ": ", first(sprint(showerror, err), 200))

for (P, v) in VALUES
    names = leaf_names(P)
    println("\n--- ", P, ": opaque ", _opaque(P), ", leaves ", leaf_types(P), ", names ", names,
            ", unstorable ", unstorable_position(P), ", walks to ", Redstone._walked_type(ProbeDual, P) === P ? "itself" : Redstone._walked_type(ProbeDual, P) === nothing ? "nothing (bound)" : "a Dual type")
    for (label, Q) in (("unpinned", P), ("pinned", Pinned{P}))
        try
            m = Model(Group((; a = Src{Q}(), b = Eat{Q}()); local_wires = ("a/p" => "b/q",)); Δt_frame = 1//10)
            init!(m)
            b = m.deployment.build
            marker = only([f.kind for n in descriptor(b).build.structure.nodes if n.path == "a" for f in n.outputs])
            println("  ", label, ": built, marker ", marker)
            label == "pinned" && _opaque(P) && continue
            for name in names
                leaf = isempty(name) ? "p" : startswith(name, "[") ? "p" * name : "p." * name
                try
                    r = gather_reads(_compile_reads(reads(v = get_output("a", leaf)), b), m.exec)
                    println("    ", leaf, " -> ", r.v)
                catch err
                    println("    ", leaf, " -> ", errline(err))
                end
            end
        catch err
            println("  ", label, ": ", errline(err))
        end
    end
end

# A y tap and a u tap on a FieldVector root input feeding a continuous consumer.
struct Lag3 <: AbstractComponent end
x_init(::Lag3) = (x = 0.0,)
u_types(::Lag3) = (k = FV3{Float64},)
y_types(::Lag3) = (y = Float64, k = FV3{Float64})
y_state(::Lag3, (; x)) = (y = x.x, k = FV3(x.x, 2x.x, 3x.x))
x_deriv(::Lag3, (; x, u)) = (x = u.k.a - u.k.b * x.x,)
sim = Simulation(fed(Lag3(), :k); Δt_frame = 1//10)
init!(sim, set(u = (in = FV3(1.0, 2.0, 3.0),)))
for (label, ts) in (("x + y=k.b", taps(x = (x = get_state("c", :x),), y = (kb = get_output("c", "k.b"),))),
                    ("u = in.a", taps(x = (x = get_state("c", :x),), u = (a = get_input_face("in.a"),))),
                    ("u = in (whole)", taps(x = (x = get_state("c", :x),), u = (k = get_input_face("in"),))),
                    ("y = k (whole)", taps(x = (x = get_state("c", :x),), y = (k = get_output("c", :k),))))
    try
        lin = linearize(sim, ts)
        println("taps ", label, ": A = ", lin.A, " C = ", lin.C, " B = ", lin.B)
    catch err
        println("taps ", label, ": ", errline(err))
    end
end

# The leaf a walk-clause diagnostic names: an unpinned producer into a pinned entry.
for P in (FV3{Float64}, SVector{2,Pt{Float64}})
    try
        build(Group((; a = Src{P}(), b = Eat{Pinned{P}}()); local_wires = ("a/p" => "b/q",)))
        println("walk clause ", P, ": built")
    catch err
        println("walk clause ", P, ": ", errline(err))
    end
end
end
