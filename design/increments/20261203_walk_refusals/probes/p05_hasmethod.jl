struct RQ{T}; w::T; x::T; y::T; z::T; end
struct Holder; q::RQ{Float64}; z::ComplexF64; n::Int; end
@noinline check(@nospecialize(P)) = hasmethod(P, Tuple{fieldtypes(P)...})
function thousand(types::Vector{Any}, i)
    hits = 0
    for _ in 1:1000
        hits += check(types[i])
    end
    hits
end
const TYPES = Any[ComplexF64, RQ{Float64}, Holder]
for i in eachindex(TYPES)
    thousand(TYPES, i)
    t = minimum(@elapsed(thousand(TYPES, i)) for _ in 1:20) / 1000
    println(rpad(string(TYPES[i]), 14), round(t * 1e6; digits = 2), " μs per hasmethod check")
end
