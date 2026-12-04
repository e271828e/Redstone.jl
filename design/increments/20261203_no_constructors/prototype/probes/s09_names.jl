# Q1 and Q2: the tuple of a struct with no positional constructor, and how a
# `FieldVector`'s leaf is named and addressed, beside an `SVector`'s.
# Run from a tree root with `julia --project=test s09_names.jl <tree>`.
module S09
const TREE = ARGS[1]
include(joinpath(TREE, "test", "repl.jl"))
using Test
include(joinpath(TREE, "test", "utils.jl"))
import Redstone: leaf_names, resolve_leaf, _kind_marker, retype
all_diags(err) = err isa DiagnosticError ? (err.carried isa Vector ? err.carried : [err.carried]) : [err]

println("tree: ", TREE)

struct ZA
    a::Float64
    b::Float64
    ZA() = new(1.0, 0.0)
end
probe_value(::Type{ZA}) = ZA()

struct PQ{P} <: AbstractComponent end
x_init(::PQ) = nothing
u_types(::PQ{P}) where {P} = (q = P,)
y_types(::PQ) = (s = Float64,)
y_feedthrough(::PQ, _) = (s = 1.0,)

println("\n--- Q1. Tuple{ZA,Float64} at a root input, (Float64, ProbeDual)")
try
    b = build(fed(PQ{Tuple{ZA,Float64}}(), :q); activations = (Float64, ProbeDual))
    for T in (Float64, ProbeDual)
        println("  ", T === Float64 ? "Float64" : "ProbeDual", ": ",
                last(only(activation(b, T).layout.root_inputs)))
    end
catch err
    for d in all_diags(err)
        println("  ", nameof(typeof(d)), " reason :", d.reason, "  inner ", d.inner,
                hasproperty(d, :cause) ? "  cause $(typeof(d.cause))" : "")
    end
end

# --- Q2 --------------------------------------------------------------------------
struct FV{T} <: FieldVector{3,T}
    x::T
    y::T
    z::T
end
StaticArrays.similar_type(::Type{<:FV}, ::Type{T}, ::Size{(3,)}) where {T} = FV{T}
struct HoldsFV{T}
    pose::FV{T}
    k::T
end
struct HoldsSV{T}
    pose::SVector{3,T}
    k::T
end
probe_value(::Type{FV{Float64}}) = FV(1.0, 2.0, 3.0)
probe_value(::Type{HoldsFV{Float64}}) = HoldsFV(FV(1.0, 2.0, 3.0), 4.0)
probe_value(::Type{HoldsSV{Float64}}) = HoldsSV(SVector(1.0, 2.0, 3.0), 4.0)
struct CFV <: FieldVector{2,Char}
    a::Char
    b::Char
end
struct HoldsC
    c::CFV
    k::Float64
end
struct HoldsCS
    c::SVector{2,Char}
    k::Float64
end

types = (SVector{3,Float64}, FV{Float64}, HoldsSV{Float64}, HoldsFV{Float64})
println("\n--- Q2a. leaf_names")
for P in types
    println("  ", rpad(string(nameof(P)), 8), " ", leaf_names(P))
end
println("\n--- Q2b. resolve_leaf")
for (P, steps) in ((SVector{3,Float64}, ((1,),)), (SVector{3,Float64}, (:x,)),
                   (FV{Float64}, ((1,),)), (FV{Float64}, (:x,)),
                   (HoldsSV{Float64}, (:pose, (1,))), (HoldsSV{Float64}, (:pose, :x)),
                   (HoldsFV{Float64}, (:pose, (1,))), (HoldsFV{Float64}, (:pose, :x)))
    r = resolve_leaf(P, steps)
    println("  ", rpad(string(nameof(P)), 8), " ", rpad(repr(steps), 14), " ",
            r isa Tuple ? "resolves to $(last(r))" : "refused :$(r.reason)")
end
println("\n--- Q2c. the descriptor's kind marker")
for P in types
    println("  ", rpad(string(nameof(P)), 8), " ", _kind_marker(P))
end
println("\n--- Q2d. the position a refusal spells, and its message")
position_fn = isdefined(Redstone, :unstorable_position) ? Redstone.unstorable_position :
                                                        Redstone.mutable_position
println("  (", nameof(position_fn), ")")
struct CharOut{P} <: AbstractComponent end
x_init(::CharOut) = nothing
y_types(::CharOut{P}) where {P} = (y = P,)
char_value(::Type{HoldsC}) = HoldsC(CFV('a', 'b'), 1.0)
char_value(::Type{HoldsCS}) = HoldsCS(SVector('a', 'b'), 1.0)
y_state(::CharOut{P}, (; t)) where {P} = (y = char_value(P),)
for P in (HoldsCS, HoldsC)
    println("  ", rpad(string(nameof(P)), 8), " position ", repr(position_fn(P)))
    err = failure(() -> build(single(CharOut{P}())))
    if err === nothing
        println("    builds")
    else
        for d in all_diags(err)
            println("    ", nameof(typeof(d)), ": ", Redstone.message(d))
        end
    end
end
println("\n--- Q2e. the walk clause's leaf at a frozen entry, and its message")
struct Emits{P} <: AbstractComponent end
x_init(::Emits) = nothing
y_types(::Emits{P}) where {P} = (y = P,)
y_state(::Emits{P}, (; t)) where {P} = (y = probe_value(P),)
struct Frozen{P} <: AbstractComponent end
x_init(::Frozen) = nothing
u_types(::Frozen{P}) where {P} = (u = Pinned{P},)
y_types(::Frozen) = (y = Float64,)
y_feedthrough(::Frozen, (; u)) = (y = 1.0,)
for P in (SVector{3,Float64}, FV{Float64}, HoldsSV{Float64}, HoldsFV{Float64})
    model = Group((; p = Emits{P}(), c = Frozen{P}()); local_wires = ("p/y" => "c/u",))
    err = failure(() -> build(model))
    if err === nothing
        println("  ", rpad(string(nameof(P)), 8), " builds")
    else
        for d in all_diags(err)
            println("  ", rpad(string(nameof(P)), 8), " ", nameof(typeof(d)),
                    hasproperty(d, :leaf) ? " leaf $(repr(d.leaf))" : "")
            println("    ", Redstone.message(d))
        end
    end
end
println("\n--- Q2f. linearization's taps and labels on a root input")
struct VecIn{P} <: AbstractComponent end
x_init(::VecIn) = nothing
u_types(::VecIn{P}) where {P} = (v = P,)
y_types(::VecIn) = (a = Float64,)
y_feedthrough(::VecIn, (; u)) = (a = u.v[1] + 2 * u.v[2],)
for (P, value) in ((SVector{3,Float64}, SVector(0.6, 0.8, 0.0)), (FV{Float64}, FV(0.6, 0.8, 0.0)))
    for spelling in ("in[1]", "in.x")
        sim = Simulation(fed(VecIn{P}(), :v); Δt_frame = 1 // 10)
        try
            init!(sim, set(u = (in = value,)))
            lin = linearize(sim, taps(x = (;), u = (v1 = get_input_face(spelling),),
                                      y = (a = get_output("c", :a),)))
            println("  ", rpad(string(nameof(P)), 8), " ", rpad(spelling, 6), " u_labels ",
                    lin.u_labels, "  D = ", lin.D)
        catch err
            ds = all_diags(err)
            println("  ", rpad(string(nameof(P)), 8), " ", rpad(spelling, 6), " ",
                    join((d isa Diagnostic ? "$(nameof(typeof(d))) :$(getproperty(d, :reason))" :
                          sprint(showerror, d) for d in ds), "; "))
        end
    end
end
end
