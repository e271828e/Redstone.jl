# F2, second pass: B with a tuple of an abstract element type admitted (B'),
# and why a SizedVector over an SVector fails conformance today.
module F2B
include(joinpath(@__DIR__, "common.jl"))
struct FVA <: FieldVector{2,Float64}; x; y; end
struct H; v::Vector{Float64}; end
struct Named{T} <: FieldVector{2,T}; x::T; y::T; end
const SUB = SubArray{Float64,1,Vector{Float64},Tuple{UnitRange{Int64}},true}
const SVV = SizedVector{2,Float64,Vector{Float64}}
const SYMSUB = SubArray{Symbol,1,Vector{Symbol},Tuple{UnitRange{Int64}},true}
_of_elements(F, E) = F === E || F <: Tuple && F isa DataType && all(==(E), fieldtypes(F)) ||
    F <: StaticArray && isconcretetype(F) && !ismutabletype(F) && eltype(F) === E &&
    all(G -> _of_elements(G, E), fieldtypes(F))
pred_B2(P) = ismutabletype(P) || P <: StaticArray && isconcretetype(P) && !isbitstype(P) &&
             !all(F -> _of_elements(F, eltype(P)), fieldtypes(P))
pred_A(P) = ismutabletype(P) || P <: StaticArray && isconcretetype(P) &&
            (any(ismutabletype, fieldtypes(P)) || isbitstype(eltype(P)) && !isbitstype(P))
for P in (SVector{2,Float64}, SMatrix{2,2,Float64,4}, Named{Float64}, MVector{2,Float64},
          SVV, SizedVector{2,Float64,SVector{2,Float64}}, SizedVector{2,Float64,MVector{2,Float64}},
          SizedVector{2,Float64,SUB}, SizedVector{2,Float64,SVV}, SizedMatrix{2,2,Float64,2,Matrix{Float64}},
          SVector{2,Symbol}, SVector{2,H}, SVector{2,Real}, SizedVector{2,Float64,AbstractVector{Float64}},
          FVA, SizedVector{2,Symbol,SYMSUB}, SizedVector{2,H,SizedVector{2,H,Vector{H}}},
          SVector{2,BigFloat}, SVector{2,SVV}, SizedVector{2,Real,SVector{2,Real}},
          SVector{0,Float64}, SizedVector{0,Float64,Vector{Float64}})
    println(rpad(string(P), 110), " A=", pred_A(P), " B'=", pred_B2(P))
end
println()
v = SizedVector{2,Float64,SVector{2,Float64}}(SVector(1.0, 2.0))
println("value type: ", typeof(v))
val(::Type{SizedVector{2,Float64,SVector{2,Float64}}}) = v
println("w0: ", outcome(() -> build(pair(PE{typeof(v)}(), PC{typeof(v)}()))))
err = try build(pair(PE{typeof(v)}(), PC{typeof(v)}())) catch e; e end
err isa Redstone.DiagnosticError && foreach(d -> println(message(d)), err.carried isa AbstractVector ? err.carried : [err.carried])
# what the store rebuilds from the flat leaves
println("reconstruct: ", typeof(Redstone.reconstruct(typeof(v), [1.0, 2.0], 0)))
end
