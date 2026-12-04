# The fixes' observable effects in the fix worktree: F1 (a callable beside a
# walked Float64), F3 (an opaque SArray's index step and marker), F5 (the hint),
# F9 (the :primitive message at the top), and what M21 changes.
module F01
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/no_constructors_fix/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: _opaque, _embed, _leaf_values, retype, _pin_hint, _kind_marker, resolve_leaf,
                 nleaves, leaf_types, unstorable_position, message

struct Scaler <: Function
    k::Float64
end
(s::Scaler)(x) = s.k * x
struct ScalerHolder{F,T}
    f::F
    v::T
end
emit(::Type{Tuple{Scaler,Float64}}) = (Scaler(2.0), 1.0)
emit(::Type{ScalerHolder{Scaler,Float64}}) = ScalerHolder(Scaler(2.0), 1.0)
struct Src{P} <: AbstractComponent end
x_init(::Src) = nothing
y_types(::Src{P}) where {P} = (o = P,)
y_state(::Src{P}, _) where {P} = (o = emit(P),)
struct User{P} <: AbstractComponent end
x_init(::User) = (x = 0.0,)
u_types(::User{P}) where {P} = (q = P,)
y_types(::User) = (s = Float64,)
y_state(::User, (; x)) = (s = x.x,)
applied((f, v)::Tuple) = f(v)
applied(h::ScalerHolder) = h.f(h.v)
x_deriv(::User, (; x, u)) = (x = applied(u.q) - x.x,)

println("closure leaf values: ", length(collect(_leaf_values(let k = 2.0; x -> k * x end))))
println("callable leaf values: ", collect(_leaf_values(Scaler(2.0))))
for P in (Tuple{Scaler,Float64}, ScalerHolder{Scaler,Float64})
    model = Group((; a = Src{P}(), b = User{P}()); local_wires = ("a/o" => "b/q",))
    try
        build(model; activations = (Float64, ProbeDual))
        sim = Simulation(model; Δt_frame = 1//10); init!(sim); step!(sim; t_plus = 0.2)
        lin = linearize(sim, taps(x = (x = get_state("b", :x),), y = (s = get_output("b", :s),)))
        println(P, ": built, A = ", lin.A, " C = ", lin.C)
    catch err
        println(P, ": ", typeof(err), " ", first(sprint(showerror, err), 300))
    end
end

# F3
println("resolve_leaf SVector{2,Symbol} [1]: ", resolve_leaf(SVector{2,Symbol}, ((1,),)))
println("resolve_leaf SVector{2,Scaler} [1]: ", resolve_leaf(SVector{2,Scaler}, ((1,),)))
println("marker SVector{2,Symbol}: ", _kind_marker(SVector{2,Symbol}))
println("marker SVector{2,Matrix}: ", _kind_marker(SVector{2,Matrix{Float64}}))
println("marker SVector{2,Float64}: ", _kind_marker(SVector{2,Float64}))
try
    b = build(single(Constant(SVector(:a, :b))))
    println("Constant(SVector(:a,:b)) builds; descriptor marker ",
            only(f for f in only(n for n in descriptor(b).build.structure.nodes if n.path == "c").outputs).kind)
catch err
    println("Constant(SVector(:a,:b)): ", first(sprint(showerror, err), 300))
end

# F5
println("hint handle: ", _pin_hint(OffsetField{D8}, OffsetField{Float64}, D8))
println("hint pinned: ", _pin_hint(Float64, D8, D8))
try
    Model(offset_model(OffsetAtLiteral()), D8; Δt_frame = 1//10)
catch err
    println("OffsetAtLiteral at D8: ", sprint(showerror, err))
end

# F9
println(message(IllegalPortType(path = "a/b", site = :port, name = :y, declared = Char,
                                reason = :primitive, position = "")))

# M21: what a mutable callable is to the walk
mutable struct MutCallable <: Function
    k::Float64
end
(m::MutCallable)(x) = m.k * x
println("MutCallable: opaque ", _opaque(MutCallable), " nleaves ", nleaves(MutCallable),
        " leaf_types ", leaf_types(MutCallable), " unstorable ", unstorable_position(MutCallable))
end
