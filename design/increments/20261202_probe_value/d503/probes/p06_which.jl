# Which method a zero-argument call reaches, and whether it is vararg, for each
# spelling the ruling names.
struct Vec3{T}; a::T; b::T; c::T; end
Vec3(xs::Real...) = Vec3(promote(xs...)...)
struct Flat3; a::Float64; b::Float64; c::Float64; end
Flat3(xs::Real...) = Flat3(promote(xs...)...)
Base.@kwdef struct KwDefault{T}; v::T = 0.5; end
Base.@kwdef struct PartialDefault; a::Float64 = 0.0; g::Int; end
struct Offset{T}; a::T; b::T; end
Offset(a = 0.25) = Offset(a, a)
struct KwOnly{T}; a::T; end
KwOnly(; a = 1.0) = KwOnly(a)
struct Both{T}; a::T; end
Both(xs::Real...) = error("vararg")
Both() = Both(3.0)
struct RQ{T}; w::T; end
RQ() = RQ(1.0)
for callee in (Vec3, Vec3{Float64}, Flat3, KwDefault, KwDefault{Float64}, PartialDefault,
               Offset, KwOnly, Both, RQ, RQ{Float64}, NamedTuple)
    has = hasmethod(callee, Tuple{})
    m = has ? which(callee, Tuple{}) : nothing
    println(rpad(string(callee), 22), has, "  ", m === nothing ? "-" :
            "isva=$(m.isva) nargs=$(m.nargs) sig=$(m.sig)")
end
