# F1: a root input with no walked form, a pinning consumer and a continuous
# abstract co-consumer that walks. What builds at nominal and at the `Dual`,
# what `show`, the descriptor and `pinning_consumers` read at nominal, and,
# under the throwaway check, the refusal's payload and message.
module F1
include(joinpath(@__DIR__, "common.jl"))
struct BP{T<:AbstractFloat} <: FieldVector{2,T}; v::T; w::T; end
abstract type AF{T} end
struct FB2{T<:AbstractFloat} <: AF{T}; v::T; end
two(c1, c2) = Group((; c = c1, d = c2); input_wires = ("in" => ("c/q", "d/q"),))
both = (Float64, ProbeDual)
models = [
    ("Pinned{BP} + AbstractVector{Float64}", two(PC{Pinned{BP{Float64}}}(), PC{AbstractVector{Float64}}())),
    ("DC{BP} + AbstractVector{Float64}", two(DC{BP{Float64}}(), PC{AbstractVector{Float64}}())),
    ("Pinned{FB2} + AF{Float64}", two(PC{Pinned{FB2{Float64}}}(), PC{AF{Float64}}())),
    ("Pinned{BP} + StaticVector{2,Float64}", two(PC{Pinned{BP{Float64}}}(), PC{StaticVector{2,Float64}}())),
    ("Pinned{BP} + DC{AbstractVector{Float64}} (discrete abstract)", two(PC{Pinned{BP{Float64}}}(), DC{AbstractVector{Float64}}())),
    ("Pinned{BP} + Pinned{AbstractVector{Float64}} (cure)", two(PC{Pinned{BP{Float64}}}(), PC{Pinned{AbstractVector{Float64}}}())),
    ("Pinned{BP} + AbstractVector{<:Real} (cure)", two(PC{Pinned{BP{Float64}}}(), PC{AbstractVector{<:Real}}())),
    ("control: Pinned{SVector} + AbstractVector{Float64}", two(PC{Pinned{SVector{2,Float64}}}(), PC{AbstractVector{Float64}}())),
]
for (label, model) in models
    println("\n== ", label)
    println("  nominal: ", outcome(() -> build(model)))
    println("  both:    ", outcome(() -> build(model; activations = both)))
    b = try build(model) catch err; err end
    if b isa Redstone.Build
        println("  pinning_consumers: ", pinning_consumers(b.structure))
        println("  descriptor root inputs: ", Redstone._root_inputs(b.structure))
        println("  show:")
        for line in split(sprint(show, MIME"text/plain"(), b), '\n')
            println("    | ", line)
        end
    elseif b isa Redstone.DiagnosticError
        ds = b.carried isa AbstractVector ? b.carried : [b.carried]
        for d in ds
            println("  payload: ", d)
            println("  message: ", message(d))
        end
        if b.structure !== nothing
            println("  failure's pinning_consumers: ", pinning_consumers(b.structure))
        end
    end
end
end
