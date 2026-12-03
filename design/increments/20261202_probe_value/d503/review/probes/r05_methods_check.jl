struct Halved{T}; a::T; b::T; end
Halved(a = 0.25) = Halved(a, a)
println(collect(methods(Halved, Tuple{})))
struct Both; a::Float64; end
Both(xs::Real...) = Both(Float64(sum(xs; init = 0)))
Both() = Both(7.0)
println(collect(methods(Both, Tuple{})), " which isva=", which(Both, Tuple{}).isva)
Base.@kwdef struct KwD{T}; v::T = 0.5; end
m = which(KwD{Float64}, Tuple{}); println(m, " kw=", Base.kwarg_decl(m))
m = which(KwD, Tuple{}); println(m, " kw=", Base.kwarg_decl(m))
