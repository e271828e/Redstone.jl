# Probe 2: is `leaf_types` safe on any authored value type (record §5, "the test for a Dual leaf")?
using Redstone, ForwardDiff, StaticArrays
import Redstone: leaf_types
mutable struct Node; next::Union{Nothing,Node}; v::Float64; end
struct Rec; inner::Vector{Rec}; end
for V in (DataType, Module, Task, Node, Rec, typeof(Float64), Type{Float64}, Vector{Vector{Float64}},
          Base.RefValue{Any}, Any, Expr, Symbol, String, Some{Any}, Union{Int,Float64})
    t = @elapsed r = try
        leaf_types(V)
    catch err
        "THROWS $(typeof(err))"
    end
    println(rpad(string(V), 30), " ", r isa AbstractVector ? "n=$(length(r)) " * string(first(r, 4)) : r, "  ($(round(t; digits = 3)) s)")
end
