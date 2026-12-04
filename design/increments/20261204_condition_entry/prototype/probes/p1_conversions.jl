# Probe 1: what each conversion the rule meets does on Julia 1.13.3.
# Run from the worktree root: julia --startup-file=no --project=test p1_conversions.jl
using Redstone, ForwardDiff, StaticArrays
import Redstone: leaf_types, _accepts
struct TagA end; struct TagB end
DA = ForwardDiff.Dual{TagA,Float64,2}; DB = ForwardDiff.Dual{TagB,Float64,2}
show_try(label, f) = try
    r = f(); println(label, " => ", typeof(r), " ", r)
catch err
    println(label, " THROWS ", typeof(err), ": ", sprint(showerror, err)[1:min(end, 300)])
    err isa MethodError && println("    MethodError f=", err.f, " args types=", map(typeof, err.args))
end
b = DB(1.0, ForwardDiff.Partials((1.0, 0.0)))
show_try("convert(DA, DB)", () -> convert(DA, b))
show_try("convert(SVector{2,DA}, SVector(b,b))", () -> convert(SVector{2,DA}, SVector(b, b)))
show_try("convert(Float64, DB)", () -> convert(Float64, b))
show_try("convert(DA, 0)", () -> convert(DA, 0))
show_try("convert(Float64, 0)", () -> convert(Float64, 0))
show_try("leaf_types(Vector{Float64})", () -> leaf_types(Vector{Float64}))
show_try("leaf_types(Vector{DA})", () -> leaf_types(Vector{DA}))
show_try("leaf_types(Dict{Symbol,Float64})", () -> leaf_types(Dict{Symbol,Float64}))
show_try("leaf_types(String)", () -> leaf_types(String))
show_try("leaf_types(Symbol)", () -> leaf_types(Symbol))
show_try("leaf_types(Function typeof(sin))", () -> leaf_types(typeof(sin)))
show_try("leaf_types(UnitRange{Int})", () -> leaf_types(UnitRange{Int}))
show_try("leaf_types(Base.RefValue{Float64})", () -> leaf_types(Base.RefValue{Float64}))
show_try("leaf_types(Complex{DA})", () -> leaf_types(Complex{DA}))
show_try("leaf_types(Tuple{Vector{DA}})", () -> leaf_types(Tuple{Vector{DA}}))
show_try("leaf_types(Nothing)", () -> leaf_types(Nothing))
show_try("leaf_types(Missing)", () -> leaf_types(Missing))
show_try("convert(SVector{2,Float64}, [1.0,2.0])", () -> convert(SVector{2,Float64}, [1.0, 2.0]))
show_try("convert(SVector{2,Float64}, [1.0,2.0,3.0])", () -> convert(SVector{2,Float64}, [1.0, 2.0, 3.0]))
show_try("convert(Float64, :a)", () -> convert(Float64, :a))
show_try("convert(Float64, \"high\")", () -> convert(Float64, "high"))
show_try("_accepts(Float64, Int, Float64)", () -> _accepts(Float64, Int, Float64))
