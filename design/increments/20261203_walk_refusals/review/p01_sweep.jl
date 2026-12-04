module P01
include(joinpath(@__DIR__, "common.jl"))
struct BT{T,A<:AbstractVector{T}}
    data::A
end
abstract type ABT{T} end
struct BT2{T,A<:AbstractVector{T}} <: ABT{T}
    data::A
end
struct FB{T<:AbstractFloat}
    v::T
end
struct BP{T<:AbstractFloat} <: FieldVector{2,T}
    v::T
    w::T
end
const TBL = BT2{Float64,Vector{Float64}}
val(::Type{TBL}) = TBL([1.0, 2.0])
val(::Type{FB{Float64}}) = FB(0.5)
val(::Type{BP{Float64}}) = BP(0.5, 1.0)
const both = (Float64, ProbeDual)
val(::Type{SVector{2,Float64}}) = SVector(1.0, 2.0)

println("== root input: pinned concrete consumer + abstract walking co-consumer")
for acts in ((), both)
    show_outcome("Pinned{TBL} + ABT{Float64} acts=$acts", () -> build(two(PC{Pinned{TBL}}(), PC{ABT{Float64}}()); activations = acts))
    show_outcome("DC{TBL} + ABT{Float64} acts=$acts", () -> build(two(DC{TBL}(), PC{ABT{Float64}}()); activations = acts))
end
println("== the same in the pre-existing pinned case (walked type exists)")
for acts in ((), both)
    show_outcome("Pinned{SV2} + AbstractVector{Float64} acts=$acts", () -> build(two(PC{Pinned{SVector{2,Float64}}}(), PC{AbstractVector{Float64}}()); activations = acts))
end
println("== wire: pinned producer to abstract walking entry (the tested direction)")
for acts in ((), both)
    show_outcome("PE{Pinned{TBL}} -> ABT{Float64} acts=$acts", () -> build(pair(PE{Pinned{TBL}}(), PC{ABT{Float64}}()); activations = acts))
    show_outcome("DE{TBL} -> PC ABT{Float64} acts=$acts", () -> build(pair(DE{TBL}(), PC{ABT{Float64}}()); activations = acts))
    show_outcome("DE{TBL} -> PC Pinned{TBL} acts=$acts", () -> build(pair(DE{TBL}(), PC{Pinned{TBL}}()); activations = acts))
    show_outcome("DE{TBL} -> DC TBL acts=$acts", () -> build(pair(DE{TBL}(), DC{TBL}()); activations = acts))
    show_outcome("PE{Pinned{SV2}} -> AbstractVector{Float64} acts=$acts", () -> build(pair(PE{Pinned{SVector{2,Float64}}}(), PC{AbstractVector{Float64}}()); activations = acts))
end

println("== state: x_init holding a bounded FieldVector")
struct XS <: AbstractComponent end
x_init(::XS) = (x = BP(1.0, 2.0),)
y_types(::XS) = (y = Float64,)
y_state(::XS, (; x)) = (y = x.x[1],)
x_deriv(::XS, (; x)) = (x = BP(0.0, 0.0),)
for acts in ((), both)
    show_outcome("XS acts=$acts", () -> build(single(XS()); activations = acts))
end
struct XS2 <: AbstractComponent end
x_init(::XS2) = (x = FB(1.0),)
y_types(::XS2) = (y = Float64,)
y_state(::XS2, (; x)) = (y = 1.0,)
x_deriv(::XS2, (; x)) = (x = FB(0.0),)
for acts in ((), both)
    show_outcome("XS2 (FB state) acts=$acts", () -> build(single(XS2()); activations = acts))
end

println("== failed build's structure through pinning_consumers / show")
err = failure(() -> build(fed(PC{FB{Float64}}(), :q)))
println("structure: ", err.structure === nothing ? "nothing" : "present")
if err.structure !== nothing
    show_outcome("pinning_consumers(err.structure)", () -> pinning_consumers(err.structure))
end
show_outcome("showerror", () -> length(sprint(showerror, err)))
end
