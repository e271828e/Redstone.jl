# Dumps the expression of the affected generators, line numbers stripped, for comparison across trees:
#   ./run.sh <tree> exprs.jl > out/exprs_<tree>.txt
using Redstone, StaticArrays, ForwardDiff
const R = Redstone
@enum Gear UP DOWN
struct Pose; q::SVector{4,Float64}; r::SVector{3,Float64}; gear::Gear; ok::Bool; end
const D = ForwardDiff.Dual{Nothing,Float64,2}
const TB = R.SignalTable{@NamedTuple{var"Core.Float64"::Vector{Float64}}}
const V = Vector{Float64}
const NT0 = NamedTuple{(),Tuple{}}
const CL = R.Clock{Float64}
types = Any[Float64, D, Gear, Pose, SVector{3,Float64}, SVector{3,D}, SMatrix{3,3,Float64,9}, Tuple{Float64,Bool,Pose},
            @NamedTuple{a::Pose, b::Tuple{Int,Float64}}, SVector{2,SVector{2,Float64}}, SVector{0,Float64}, @NamedTuple{}]
address(P) = R.CellAddr{P,length(R.leaf_eltypes(P))}
calls = Any[]
for P in types
    push!(calls, (R.reconstruct, (Type{P}, V, Int)), (R.flatten!, (V, Int, P)),
          (R.gather_cell, (TB, address(P))), (R.scatter_cell!, (TB, address(P), P)),
          (R.scatter_group!, (TB, address(P), P, Type{Float64}, String, Symbol)))
    for T in (Float64, D), W in types      # the matching pairs, the embedded ones and the refused ones
        push!(calls, (R.scatter_group!, (TB, NamedTuple{(:p,),Tuple{address(P)}}, NamedTuple{(:p,),Tuple{W}}, Type{T}, String, Symbol)),
              (R.flatten_state!, (V, Int, NamedTuple{(:p,),Tuple{W}}, Type{NamedTuple{(:p,),Tuple{P}}}, Type{T}, String, Symbol, Symbol, Nothing)),
              (R.flatten_state!, (V, Int, W, Type{P}, Type{T}, String, Symbol, Symbol, Nothing)))
    end
end
for X in (Nothing, SVector{3,Float64}, @NamedTuple{q::Float64, v::D}), fields in ((:x, :s, :m, :u, :y_x, :y_s, :y, :ws, :t, :Δt), (:x,), (), (:u, :t))
    push!(calls, (R.make_bundle, (R.StageEntry{typeof(sin),Int,X,fields,NT0,NT0,NT0,CL,Nothing,Nothing,Nothing}, TB, V)),
          (R.make_bundle, (R.RHSEntry{Int,X,fields,NT0,NT0,CL,Nothing,Nothing}, TB, V)),
          (R.make_bundle, (R.UpdateEntry{Int,fields,NT0,NT0,CL,Nothing,Nothing}, TB, V)),
          (R.make_bundle, (R.EventEntry{typeof(sin),typeof(cos),Nothing,Int,X,fields,NT0,NT0,CL,Nothing,Nothing}, TB, V)),
          (R.make_handler_bundle, (R.EventEntry{typeof(sin),typeof(cos),Nothing,Int,X,fields,NT0,NT0,CL,Nothing,Nothing}, TB, V)))
end
for n in (1, 3, 40)
    K = ntuple(i -> Symbol(:c, i), n)
    push!(calls, (R.map_input, (NamedTuple{K,NTuple{n,Float64}}, R.TableBinding{NamedTuple{K,NTuple{n,Float64}}})))
end
println(length(calls), " signatures")
for (f, types) in calls
    m = which(f, types)
    isdefined(m, :generator) || (println("not generated: ", f, " ", types); continue)
    env = ccall(:jl_type_intersection_with_env, Any, (Any, Any), Tuple{typeof(f),types...}, m.sig)[2]
    expr = m.generator.gen(env..., typeof(f), types...)
    println(f, " ", types, "\n  "); Meta.dump(expr isa Expr ? Base.remove_linenums!(deepcopy(expr)) : expr; maxdepth = 40)
end
