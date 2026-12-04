module P07
include(joinpath(@__DIR__, "common.jl"))
abstract type ABT{T} end
struct BT2{T,A<:AbstractVector{T}} <: ABT{T}
    data::A
end
struct BP{T<:AbstractFloat} <: FieldVector{2,T}
    v::T
    w::T
end
struct BPW{T<:Real} <: FieldVector{2,T}   # the widened bound
    v::T
    w::T
end
const TBL = BT2{Float64,Vector{Float64}}
val(::Type{TBL}) = TBL([1.0, 2.0])
val(::Type{BPW{Float64}}) = BPW(1.0, 2.0)
both = (Float64, ProbeDual)
for acts in ((), both)
    n = length(acts)
    show_outcome("cure 1: Pinned{ABT{Float64}} fed by Pinned producer [$n]", () -> build(pair(PE{Pinned{TBL}}(), PC{Pinned{ABT{Float64}}}()); activations = acts))
    show_outcome("cure 1: Pinned{ABT{Float64}} fed by discrete producer [$n]", () -> build(pair(DE{TBL}(), PC{Pinned{ABT{Float64}}}()); activations = acts))
    show_outcome("cure 2: ABT (UnionAll) fed by Pinned producer [$n]", () -> build(pair(PE{Pinned{TBL}}(), PC{ABT}()); activations = acts))
    show_outcome("widened bound BPW walks on a wire [$n]", () -> build(pair(PE{BPW{Float64}}(), PC{BPW{Float64}}()); activations = acts))
    show_outcome("root input fed two: Pinned{BP} + Pinned{AbstractVector{Float64}} [$n]", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{Pinned{AbstractVector{Float64}}}()); activations = acts))
    show_outcome("root input fed two: Pinned{BP} + AbstractVector (UnionAll) [$n]", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{AbstractVector}()); activations = acts))
end
b = build(pair(PE{BPW{Float64}}(), PC{BPW{Float64}}()); activations = both)
println("BPW cell at Dual: ", _port_type(activation(b, ProbeDual).layout.addr[("a", :o)]))
end
