# R5's edge on the unparameterized name: which vararg idioms the new branch
# now calls, and what the frame does with a stack overflow.
using Redstone
import Redstone: synthesize_probe_value, DiagnosticError, diagnostic, message

attempt(P) = try
    v = synthesize_probe_value(P); "value $(repr(v))"
catch err
    err isa DiagnosticError ? "framed: " * first(split(message(diagnostic(err)), '\n')) *
                              " | cause " * string(typeof(diagnostic(err).cause)) :
    "raw $(typeof(err))"
end

# The recursive promote idiom.
struct Vec3{T}; a::T; b::T; c::T; end
Vec3(xs::Real...) = Vec3(promote(xs...)...)
# A splat into the parametric constructor.
struct Vec3c{T}; a::T; b::T; c::T; end
Vec3c(xs::T...) where {T<:Real} = Vec3c{T}(xs...)
# An untyped splat into the parametric constructor.
struct Vec3d{T}; a::T; b::T; c::T; end
Vec3d(xs...) = Vec3d{Float64}(xs...)
# A non-parametric struct with the same idiom: the pre-D-503 edge, for contrast.
struct Flat3; a::Float64; b::Float64; c::Float64; end
Flat3(xs::Real...) = Flat3(map(Float64, xs)...)
# A keyword-only outer constructor on the name.
struct KwOnly{T}; a::T; end
KwOnly(; a = 1.0) = KwOnly(a)

for P in (eval(Meta.parse(ARGS[1])),)
    println(rpad(string(P), 18), hasmethod(P, Tuple{}), " ",
            hasmethod(P.name.wrapper, Tuple{}), "  ", attempt(P))
end
