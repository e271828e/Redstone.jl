module P06
include(joinpath(@__DIR__, "common.jl"))
struct FB{T<:AbstractFloat}
    v::T
end
abstract type ABT{T} end
struct BT2{T,A<:AbstractVector{T}} <: ABT{T}
    data::A
end
struct WA{A<:AbstractVector{Float64}}
    a::A
end
const TBL = BT2{Float64,Vector{Float64}}
val(::Type{TBL}) = TBL([1.0, 2.0])
val(::Type{FB{Float64}}) = FB(0.5)
val(::Type{WA{SVector{2,Float64}}}) = WA(SVector(1.0, 2.0))
function msgs(label, f)
    println("== ", label)
    err = failure(f)
    if err === nothing
        println("   built")
    else
        for d in (err.carried isa AbstractVector ? err.carried : [err.carried])
            println("   [", typeof(d).name.name, "] ", message(d))
        end
    end
end
msgs("scalar_bound, wire, both ends", () -> build(pair(PE{TBL}(), PC{TBL}())))
msgs("scalar_bound, root input consumer", () -> build(fed(PC{FB{Float64}}(), :q)))
msgs("scalar_bound, NoFeedthrough face", () -> build(fed(PC{NoFeedthrough{FB{Float64}}}(), :q)))
msgs("scalar_bound, bound on non-scalar parameter", () -> build(fed(PC{WA{SVector{2,Float64}}}(), :q)))
msgs("scalar_bound, bare contract", () -> build(single(PE{FB{Float64}}())))
msgs("WFAFE new arm, pinned continuous producer", () -> build(pair(PE{Pinned{TBL}}(), PC{ABT{Float64}}())))
msgs("WFAFE new arm, discrete producer", () -> build(pair(DE{TBL}(), PC{ABT{Float64}}())))
msgs("WFAFE new arm, NoFeedthrough abstract entry", () -> build(pair(PE{Pinned{TBL}}(), PC{NoFeedthrough{ABT{Float64}}}())))
val(::Type{SVector{3,Float64}}) = SVector(1.0, 2.0, 3.0)
msgs("WFAFE old arm, walking producer into pinned concrete", () -> build(pair(PE{SVector{3,Float64}}(), PC{Pinned{SVector{3,Float64}}}())))
end
