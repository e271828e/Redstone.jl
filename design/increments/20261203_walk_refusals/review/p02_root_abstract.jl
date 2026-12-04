module P02
include(joinpath(@__DIR__, "common.jl"))
struct BP{T<:AbstractFloat} <: FieldVector{2,T}
    v::T
    w::T
end
struct FB{T<:AbstractFloat}
    v::T
end
abstract type AF{T} end
struct FB2{T<:AbstractFloat} <: AF{T}
    v::T
end
const both = (Float64, ProbeDual)
println("== root input of a type with no walked form: a pinning consumer and an abstract walking co-consumer")
for acts in ((), both)
    show_outcome("Pinned{BP} + AbstractVector{Float64} acts=$(length(acts))", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{AbstractVector{Float64}}()); activations = acts))
    show_outcome("DC{BP} + AbstractVector{Float64} acts=$(length(acts))", () -> build(two(DC{BP{Float64}}(), PC{AbstractVector{Float64}}()); activations = acts))
    show_outcome("Pinned{FB2} + AF{Float64} acts=$(length(acts))", () -> build(two(PC{Pinned{FB2{Float64}}}(), PC{AF{Float64}}()); activations = acts))
    show_outcome("Pinned{BP} + StaticVector{2,Float64} acts=$(length(acts))", () -> build(two(PC{Pinned{BP{Float64}}}(), PC{StaticVector{2,Float64}}()); activations = acts))
end
println("== the wire analogue")
val(::Type{BP{Float64}}) = BP(1.0, 2.0)
val(::Type{FB2{Float64}}) = FB2(1.0)
for acts in ((), both)
    show_outcome("PE{Pinned{BP}} -> AbstractVector{Float64} acts=$(length(acts))", () -> build(pair(PE{Pinned{BP{Float64}}}(), PC{AbstractVector{Float64}}()); activations = acts))
    show_outcome("PE{Pinned{FB2}} -> AF{Float64} acts=$(length(acts))", () -> build(pair(PE{Pinned{FB2{Float64}}}(), PC{AF{Float64}}()); activations = acts))
end
println("== the root case where a lift exists, for comparison")
for acts in ((), both)
    show_outcome("Pinned{SV2} + AbstractVector{Float64} acts=$(length(acts))", () -> build(two(PC{Pinned{SVector{2,Float64}}}(), PC{AbstractVector{Float64}}()); activations = acts))
end
# Abstract consumer's cell at the Dual when it builds
b = build(two(PC{Pinned{SVector{2,Float64}}}(), PC{AbstractVector{Float64}}()); activations = both)
println("SV2 root cell at Dual: ", Redstone._port_type(activation(b, ProbeDual).layout.addr[("", :in)]))
end
