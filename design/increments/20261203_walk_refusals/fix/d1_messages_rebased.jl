# D1: the message at its four raisers, rendered whole, and both cures built at
# each at both activations.
module D1
include(joinpath(@__DIR__, "common.jl"))
struct BP{T<:AbstractFloat} <: FieldVector{2,T}; v::T; w::T; end
val(::Type{BP{Float64}}) = BP(1.0, 2.0)
val(::Type{Pose3}) = Pose3(1.0, 2.0, 3.0)
# The strict chain (6d9f7c47): a struct's probe value comes from its owner.
Redstone.probe_value(::Type{Pose3}) = Pose3(0.0, 0.0, 0.0)
Redstone.probe_value(::Type{BP{Float64}}) = BP(0.0, 0.0)
two(c1, c2) = Group((; c = c1, d = c2); input_wires = ("in" => ("c/q", "d/q"),))
both = (Float64, ProbeDual)
raisers = [
    ("pinned bounded type on a wire", E -> pair(PE{Pinned{BP{Float64}}}(), PC{E}())),
    ("Pose3 on a wire", E -> pair(PE{Pose3}(), PC{E}())),
    ("bounded root input pinned by a consumer", E -> two(PC{Pinned{BP{Float64}}}(), PC{E}())),
    ("Pose3 root input", E -> two(PC{Pose3}(), PC{E}())),
]
for (label, mk) in raisers
    println("== ", label)
    err = try build(mk(AbstractVector{Float64})); nothing catch e; e end
    for d in (err.carried isa AbstractVector ? err.carried : [err.carried])
        println("  ", d)
        println("  MESSAGE: ", message(d))
    end
    for cure in (Pinned{AbstractVector{Float64}}, AbstractVector{<:Real})
        println("  cure ", cure, ": ", outcome(() -> build(mk(cure); activations = both)))
    end
end
end
