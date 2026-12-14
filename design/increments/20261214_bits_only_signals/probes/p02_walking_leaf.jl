# R10 and the §8.2 observation. Run from wt: julia --project=test --startup-file=no ../probes/p02_walking_leaf.jl
using Redstone, StaticArrays, ForwardDiff
import Redstone: AbstractComponent, x_init, u_types, y_types, y_feedthrough, build, diagnostics,
                 DiagnosticError, Group, Pinned, Marker, retype, _walking_leaf, _accepts_wire,
                 leaf_types, refused_position, _walked_type
fail(f) = try f(); nothing catch err; err end
show_diags(label, f) = (err = fail(f);
    println(label, " => ", err === nothing ? "builds" :
            err isa DiagnosticError ? [(nameof(typeof(d)), [n => getfield(d, n) for n in fieldnames(typeof(d))
                                          if n in (:site, :face, :leaf, :reason, :position, :declared, :observed)])
                                       for d in diagnostics(err)] :
            sprint(showerror, err)[1:min(end, 400)]))

# R10: a user `Real` atom with a walked parameter.
struct MyAngle{T<:Real} <: Real
    v::T
end
Base.zero(::Type{MyAngle{T}}) where {T} = MyAngle(zero(T))
Base.convert(::Type{MyAngle{T}}, a::MyAngle) where {T} = MyAngle(T(a.v))
println("retype(Marker, MyAngle{Float64}) = ", retype(Marker, MyAngle{Float64}))
println("leaf_types(MyAngle{Float64}) = ", leaf_types(MyAngle{Float64}))
P_M, V_M = MyAngle{Float64}, retype(Marker, MyAngle{Float64})
println("_accepts_wire(P_M, V_M, Marker) = ", _accepts_wire(P_M, V_M, Marker))
println("_walking_leaf(P_M, V_M) = ", _walking_leaf(P_M, V_M))

struct AngleOut <: AbstractComponent end
x_init(::AngleOut) = (x = 0.0,)
Redstone.x_deriv(::AngleOut, (; x)) = (x = 1.0,)
y_types(::AngleOut) = (a = MyAngle{Float64},)
Redstone.y_state(::AngleOut, (; x)) = (a = MyAngle(x.x),)
struct AngleIn <: AbstractComponent end
x_init(::AngleIn) = nothing
u_types(::AngleIn) = (a = Pinned{MyAngle{Float64}},)
y_types(::AngleIn) = (s = Float64,)
y_feedthrough(::AngleIn, (; u)) = (s = u.a.v,)
show_diags("walked MyAngle into a pinned MyAngle entry",
           () -> build(Group((; src = AngleOut(), c = AngleIn()); local_wires = ("src/a" => "c/a",))))

# A walked `Float64` into a pinned entry, for comparison (the first arm).
struct FOut <: AbstractComponent end
x_init(::FOut) = (x = 0.0,)
Redstone.x_deriv(::FOut, (; x)) = (x = 1.0,)
y_types(::FOut) = (a = Float64,)
Redstone.y_state(::FOut, (; x)) = (a = x.x,)
struct FIn <: AbstractComponent end
x_init(::FIn) = nothing
u_types(::FIn) = (a = Pinned{Float64},)
y_types(::FIn) = (s = Float64,)
y_feedthrough(::FIn, (; u)) = (s = u.a,)
show_diags("walked Float64 into a pinned Float64 entry",
           () -> build(Group((; src = FOut(), c = FIn()); local_wires = ("src/a" => "c/a",))))

# §8.2's illustrative bound: `Table{T, A<:AbstractVector{T}}` over an `SVector`.
struct Table{T,A<:AbstractVector{T}}
    data::A
end
println("retype(Marker, Table{Float64,SVector{8,Float64}}) = ",
        _walked_type(Marker, Table{Float64,SVector{8,Float64}}))
println("retype(Marker, Table{Float64,Vector{Float64}}) = ",
        _walked_type(Marker, Table{Float64,Vector{Float64}}))
println("refused_position(Table{Float64,SVector{8,Float64}}) = ",
        refused_position(Table{Float64,SVector{8,Float64}}))
struct TableOut <: AbstractComponent end
x_init(::TableOut) = (x = 0.0,)
Redstone.x_deriv(::TableOut, (; x)) = (x = 1.0,)
y_types(::TableOut) = (t = Table{Float64,SVector{8,Float64}},)
Redstone.y_state(::TableOut, (; x)) = (t = Table{typeof(x.x),SVector{8,typeof(x.x)}}(SVector{8}(ntuple(_ -> x.x, 8))),)
show_diags("Table{Float64,SVector{8,Float64}} port, walked",
           () -> build(Group((; t = TableOut())); activations = (Float64, Redstone.LinearizeDual)))

# R8: a self-referential immutable struct.
struct Node
    next::Node
    Node() = new()
end
r8 = fail(() -> refused_position(Node))
println("refused_position(Node) => ", r8 === nothing ? refused_position(Node) : sprint(showerror, r8)[1:min(end, 200)])
