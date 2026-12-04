module P05
include(joinpath(@__DIR__, "common.jl"))
struct FB{T<:AbstractFloat}
    v::T
end
struct WA{A<:AbstractVector{Float64}}   # a bound on a parameter that is no scalar
    a::A
end
struct MyReal{T<:AbstractFloat} <: Real # a bounded custom real leaf
    v::T
end
val(::Type{FB{Float64}}) = FB(0.5)
val(::Type{WA{SVector{2,Float64}}}) = WA(SVector(1.0, 2.0))
val(::Type{MyReal{Float64}}) = MyReal(0.5)
val(::Type{SVector{2,P}}) where {P} = SVector(val(P), val(P))
val(::Type{NamedTuple{(:a,),Tuple{P}}}) where {P} = (a = val(P),)
val(::Type{Tuple{P,Float64}}) where {P} = (val(P), 1.0)
const WAS = WA{SVector{2,Float64}}
both = (Float64, ProbeDual)
cases = Pair{String,Any}[
  "FB" => FB{Float64},
  "no-scalar bound WA{SVector}" => WAS,
  "custom bounded Real" => MyReal{Float64},
  "two down SVector{2,FB}" => SVector{2,FB{Float64}},
  "two down NT{a::FB}" => @NamedTuple{a::FB{Float64}},
  "two down Tuple{FB,Float64}" => Tuple{FB{Float64},Float64},
]
for (label, P) in cases
    println("== $label")
    for acts in ((), both)
        n = length(acts)
        show_outcome("  wire PE{P} -> PC{P} [$n]", () -> build(pair(PE{P}(), PC{P}()); activations = acts))
        show_outcome("  wire PE{Pinned} -> PC{Pinned} [$n]", () -> build(pair(PE{Pinned{P}}(), PC{Pinned{P}}()); activations = acts))
        show_outcome("  wire PE{Pinned} -> PC{NoFeedthrough{P}} [$n]", () -> build(pair(PE{Pinned{P}}(), PC{NoFeedthrough{P}}()); activations = acts))
        show_outcome("  wire PE{Pinned} -> PC{NoFeedthrough{Pinned{P}}} [$n]", () -> build(pair(PE{Pinned{P}}(), PC{NoFeedthrough{Pinned{P}}}()); activations = acts))
        show_outcome("  wire PE{Pinned} -> DC{P} [$n]", () -> build(pair(PE{Pinned{P}}(), DC{P}()); activations = acts))
        show_outcome("  wire DE{P} -> DC{P} [$n]", () -> build(pair(DE{P}(), DC{P}()); activations = acts))
        show_outcome("  wire DE{P} -> PC{Pinned{P}} [$n]", () -> build(pair(DE{P}(), PC{Pinned{P}}()); activations = acts))
        show_outcome("  root PC{P} [$n]", () -> build(fed(PC{P}(), :q); activations = acts))
        show_outcome("  root PC{Pinned{P}} [$n]", () -> build(fed(PC{Pinned{P}}(), :q); activations = acts))
        show_outcome("  root PC{NoFeedthrough{Pinned{P}}} [$n]", () -> build(fed(PC{NoFeedthrough{Pinned{P}}}(), :q); activations = acts))
        show_outcome("  root DC{P} [$n]", () -> build(fed(DC{P}(), :q); activations = acts))
        show_outcome("  output PE{P} alone [$n]", () -> build(single(PE{P}()); activations = acts))
    end
end
println("== state: x_init holding a bounded custom Real")
struct XR <: AbstractComponent end
x_init(::XR) = (x = MyReal(1.0),)
y_types(::XR) = (y = Float64,)
y_state(::XR, (; x)) = (y = 1.0,)
x_deriv(::XR, (; x)) = (x = MyReal(0.0),)
for acts in ((), both)
    show_outcome("XR [$(length(acts))]", () -> build(single(XR()); activations = acts))
end
end
