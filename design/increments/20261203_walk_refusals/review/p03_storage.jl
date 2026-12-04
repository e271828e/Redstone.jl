module P03
include(joinpath(@__DIR__, "common.jl"))
mutable struct MFV <: FieldVector{2,Float64}
    a::Float64
    b::Float64
end
struct IFV <: FieldVector{2,Float64}
    a::Float64
    b::Float64
end
struct Holder{A}
    a::A
    k::Float64
end
const SM = SizedMatrix{2,2,Float64,2,Matrix{Float64}}
const SVM = SizedVector{2,Float64,MVector{2,Float64}}
const SVV = SizedVector{2,Float64,Vector{Float64}}
const SVSV = SizedVector{2,Float64,SizedVector{2,Float64,Vector{Float64}}}
v = [1.0, 2.0, 3.0]
const SUB = typeof(view(v, 1:2))
const SVSUB = SizedVector{2,Float64,SUB}
const SVSV_ok = SizedVector{2,Float64,SVector{2,Float64}}
types = Pair{String,Any}[
  "SizedMatrix over Matrix" => SM,
  "SizedVector over MVector" => SVM,
  "mutable FieldVector" => MFV,
  "SizedVector over SizedVector over Vector" => SVSV,
  "SizedVector over SubArray" => SVSUB,
  "SizedVector over SVector" => SVSV_ok,
  "immutable FieldVector" => IFV,
]
println("== mutable_position, _stored_mutable, _walked_type(Marker), _walked_type(ProbeDual)")
for (label, P) in types
    wm = try Redstone._walked_type(Marker, P) catch err; "THROWS $(typeof(err))" end
    println(rpad(label, 45), " mp=", mutable_position(P), "  stored=", Redstone._stored_mutable(P), "  walked(M)=", wm)
end
println("== nested: in a struct field, a Tuple, a NamedTuple, an SVector")
for (label, P) in types
    for (wl, W) in (("Holder", Holder{P}), ("Tuple", Tuple{P,Float64}), ("NT", @NamedTuple{a::P, k::Float64}), ("SVector", SVector{2,P}))
        wm = try Redstone._walked_type(Marker, W) catch err; "THROWS $(typeof(err))" end
        println(rpad("$wl{$label}", 60), " mp=", mutable_position(W), "  walked(M)=", wm === nothing ? "nothing" : wm isa String ? wm : "ok")
    end
end
println("== builds: wire, root input, Pinned root input; nominal and both")
constructed(::Type{SM}) = SM([1.0 2.0; 3.0 4.0])
constructed(::Type{SVM}) = SVM(MVector(1.0, 2.0))
constructed(::Type{MFV}) = MFV(1.0, 2.0)
constructed(::Type{SVSV}) = SVSV(SizedVector{2,Float64,Vector{Float64}}([1.0, 2.0]))
constructed(::Type{SVSUB}) = SVSUB(view([1.0, 2.0, 3.0], 1:2))
constructed(::Type{SVSV_ok}) = SVSV_ok(SVector(1.0, 2.0))
constructed(::Type{IFV}) = IFV(1.0, 2.0)
constructed(::Type{Holder{P}}) where {P} = Holder(constructed(P), 1.0)
constructed(::Type{Tuple{P,Float64}}) where {P} = (constructed(P), 1.0)
constructed(::Type{NamedTuple{(:a, :k),Tuple{P,Float64}}}) where {P} = (a = constructed(P), k = 1.0)
constructed(::Type{SVector{2,P}}) where {P} = SVector(constructed(P), constructed(P))
val(::Type{P}) where {P} = constructed(P)
for (label, P) in types, (wl, W) in (("", P), ("Holder", Holder{P}), ("Tuple", Tuple{P,Float64}), ("NT", @NamedTuple{a::P, k::Float64}), ("SVector", SVector{2,P}))
    for acts in ((), (Float64, ProbeDual))
        show_outcome("wire $wl{$label} acts=$(length(acts))", () -> build(pair(PE{W}(), PC{W}()); activations = acts))
        show_outcome("root $wl{$label} acts=$(length(acts))", () -> build(fed(PC{W}(), :q); activations = acts))
        show_outcome("root Pinned $wl{$label} acts=$(length(acts))", () -> build(fed(PC{Pinned{W}}(), :q); activations = acts))
    end
end
end
