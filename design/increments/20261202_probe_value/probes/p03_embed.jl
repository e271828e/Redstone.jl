# Whether the probe's own lift, `_embed`, carries a nominal probe value to the
# cell type of a Dual activation, for an override written at `Float64` alone.
using Redstone, StaticArrays, Unitful
import Redstone: probe_value, ProbeDual, retype, _embed
@enum Gear up down
struct Ranged{T}; v::T; end
probe_value(::Type{Ranged{Float64}}) = Ranged(0.5)
struct WithDefault; a::Float64; g::Gear; end
WithDefault() = WithDefault(0.5, down)
probe_value(::Type{T}) where {T<:Number} = zero(T)
probe_value(::Type{P}) where {P<:StaticArray} = P(ntuple(_ -> probe_value(eltype(P)), length(P)))
probe_value(::Type{P}) where {P<:Tuple} = map(probe_value, fieldtypes(P))
probe_value(::Type{P}) where {P<:NamedTuple} = P(map(probe_value, fieldtypes(P)))
for P in (Ranged{Float64}, WithDefault, Tuple{Float64,Ranged{Float64}}, SVector{2,WithDefault},
          @NamedTuple{a::Float64, g::Gear}, ComplexF64, typeof(1.0u"m"), SVector{2,Gear})
    cell = retype(ProbeDual, P)
    lifted = _embed(cell, probe_value(P), ProbeDual)
    println(rpad(string(P), 48), " => ", typeof(lifted) === cell)
end
