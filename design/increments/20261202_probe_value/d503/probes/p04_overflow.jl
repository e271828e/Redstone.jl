# Why a stack overflow out of the name's method leaves the chain raw.
using Redstone
import Redstone: probe_value, DiagnosticError, UserCodeFraming, _passes_chain
struct Vec3{T}; a::T; b::T; c::T; end
Vec3(xs::Real...) = Vec3(promote(xs...)...)
f() = try Vec3() catch err; "caught $(typeof(err)) passes=$(_passes_chain(err))" end
println("plain catch: ", f())
g() = try probe_value(Vec3{Float64}) catch err; "probe_value: $(typeof(err))" end
println(g())
