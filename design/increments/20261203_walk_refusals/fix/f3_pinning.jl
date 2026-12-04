# F3's arm: is a `Pinned` or discrete abstract co-consumer listed as pinning, at
# a root input that walks and at one with no walked type?
module F3
include(joinpath(@__DIR__, "common.jl"))
struct BP{T<:AbstractFloat} <: FieldVector{2,T}; v::T; w::T; end
two(c1, c2) = Group((; c = c1, d = c2); input_wires = ("in" => ("c/q", "d/q"),))
for (label, R) in (("walks: SVector{2,Float64}", SVector{2,Float64}), ("no walked type: BP{Float64}", BP{Float64}))
    for (clabel, co) in (("Pinned{AbstractVector{Float64}}", PC{Pinned{AbstractVector{Float64}}}()),
                         ("discrete AbstractVector{Float64}", DC{AbstractVector{Float64}}()))
        b = build(two(PC{Pinned{R}}(), co))
        println(rpad("$label + $clabel", 70), [c.path for c in only(pinning_consumers(b.structure))])
    end
end
end
