# A vararg constructor and the walk's positional call on the concrete type, at
# `Float64` and at the `Dual`: which method the call reaches, whether
# `hasmethod(P, Tuple{fieldtypes(P)...})` says so truly, and what the walk's
# call does. A call that may recurse runs in a child process.
module W03
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/walk_refusals/test"
include(joinpath(WT, "repl.jl"))
using Test
include(joinpath(WT, "utils.jl"))
import Redstone: reconstruct, retype, ProbeDual

const DEFS = """
# D-505's idiom, on the name: the concrete call has the default inner method.
struct Vec3{T<:Real}
    a::T; b::T; c::T
end
Vec3(xs::Real...) = Vec3(promote(xs...)...)
# The same on a type that is not parametric.
struct Flat3
    a::Float64; b::Float64; c::Float64
end
Flat3(xs::Real...) = Flat3(promote(xs...)...)
# A vararg inner method that is the type's only constructor, and builds.
struct Splat3{T}
    a::T; b::T; c::T
    Splat3{T}(xs::Real...) where {T} = new{T}(xs...)
end
# A vararg method on the concrete type that forwards to itself where the
# positional one does not match: a positional method at `Float64` alone.
struct Narrow3{T}
    a::T; b::T; c::T
    Narrow3{T}(a::Float64, b::Float64, c::Float64) where {T} = new{T}(a, b, c)
end
Narrow3{T}(xs::Real...) where {T} = Narrow3{T}(promote(xs...)...)
"""
eval(Meta.parseall(DEFS))

reached(P) = (m = which(P, Tuple{fieldtypes(P)...}); string(m.isva ? "vararg " : "", m.sig))

for P in (Vec3{Float64}, Vec3{ProbeDual}, Flat3, Splat3{Float64}, Splat3{ProbeDual},
          Narrow3{Float64}, Narrow3{ProbeDual})
    println("\n--- ", P)
    println("  retype(ProbeDual, P) = ", retype(ProbeDual, P))
    println("  hasmethod(P, fieldtypes) = ", hasmethod(P, Tuple{fieldtypes(P)...}))
    println("  reached: ", reached(P))
end

# The walk's call, each in a child, so an overflow kills the child alone.
function child(P::String, leaf::String)
    script = DEFS * """
    using ForwardDiff
    const D = ForwardDiff.Dual{Nothing,Float64,1}
    leaf = $leaf
    f(a, b, c) = try $P(a, b, c) catch err; err end
    r = f(leaf, leaf, leaf)
    println("  walk's call ", $(repr(P)), ": ", r isa Exception ? string(typeof(r)) : repr(r))
    """
    cmd = `$(Base.julia_cmd()) --startup-file=no --project=$WT -e $script`
    out = IOBuffer()
    ok = success(pipeline(ignorestatus(cmd); stdout = out, stderr = out))
    text = String(take!(out))
    line = findfirst(l -> occursin("walk's call", l), split(text, '\n'))
    println(line === nothing ? "  walk's call $P: child died, no result line; first stderr line: " *
                               first(split(text, '\n')) : split(text, '\n')[line])
end
println()
child("Vec3{Float64}", "1.0")
child("Vec3{D}", "D(1.0)")
child("Flat3", "1.0")
child("Splat3{Float64}", "1.0")
child("Splat3{D}", "D(1.0)")
child("Narrow3{Float64}", "1.0")
child("Narrow3{D}", "D(1.0)")
end
