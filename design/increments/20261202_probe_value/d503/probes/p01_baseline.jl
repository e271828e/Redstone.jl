# Baseline on the pristine worktree: the defect, the facts, the remedies the
# lift's frame will name, and which Base types' unparameterized names have a
# zero-argument method.
using Redstone, StaticArrays, ForwardDiff
import Redstone: probe_value, synthesize_probe_value, AbstractComponent, x_init, u_types,
                 y_types, y_feedthrough, build, Group, activation, diagnostics, diagnostic,
                 message, DiagnosticError, Pinned, ProbeDual, Build

failure(f) = try f(); nothing catch err; err end
fed(c, port) = Group((; c = c); input_wires = ("in" => "c/$port",))

struct RQ{T}
    w::T; x::T; y::T; z::T
    function RQ{T}(w, x, y, z) where {T}
        n = sqrt(w^2 + x^2 + y^2 + z^2)
        new{T}(w / n, x / n, y / n, z / n)
    end
end
RQ(w::T, x::T, y::T, z::T) where {T} = RQ{T}(w, x, y, z)
RQ() = RQ(1.0, 0.0, 0.0, 0.0)

Base.@kwdef struct KwQ{T}
    a::T = 0.5
end

struct Probed{P} <: AbstractComponent end
x_init(::Probed) = nothing
u_types(::Probed{P}) where {P} = (q = P,)
y_types(::Probed) = (s = Float64,)
y_feedthrough(::Probed, _) = (s = 1.0,)

println("hasmethod(RQ{Float64}, ()) = ", hasmethod(RQ{Float64}, Tuple{}))
println("hasmethod(RQ, ()) = ", hasmethod(RQ, Tuple{}))
println("hasmethod(KwQ{Float64}, ()) = ", hasmethod(KwQ{Float64}, Tuple{}))
println("synthesize RQ{Float64} = ", synthesize_probe_value(RQ{Float64}))
println("hasmethod(NamedTuple, ()) = ", hasmethod(NamedTuple, Tuple{}), " -> ", NamedTuple())
println("hasmethod(Tuple, ()) = ", hasmethod(Tuple, Tuple{}))

# Which parametric Base/stdlib/StaticArrays types' names have a zero-arg method.
for W in (Complex, Rational, Pair, Some, NamedTuple, Tuple, UnitRange, StepRange,
          Base.OneTo, StepRangeLen, LinRange, Base.TwicePrecision, SVector, SArray,
          MVector, Val, Base.RefValue, ForwardDiff.Dual, ForwardDiff.Partials,
          Base.Pairs, Base.Iterators.Zip, Base.Generator)
    has = hasmethod(W, Tuple{})
    out = has ? (try repr(W()) catch err "throws $(typeof(err))" end) : "-"
    println(rpad(string(W), 30), has, "  ", out)
end

# The lift frame's remedies: `Pinned` on the entry keeps the input at Float64.
struct FloatOnly{T}
    v::T
    FloatOnly{T}(v) where {T} =
        T === Float64 ? new{T}(v) : throw(ArgumentError("FloatOnly takes Float64 alone"))
end
struct PinnedProbed{P} <: AbstractComponent end
x_init(::PinnedProbed) = nothing
u_types(::PinnedProbed{P}) where {P} = (q = Pinned{P},)
y_types(::PinnedProbed) = (s = Float64,)
y_feedthrough(::PinnedProbed, _) = (s = 1.0,)
err = failure(() -> build(fed(Probed{FloatOnly{Float64}}(), :q); activations = (Float64, ProbeDual)))
println("unpinned FloatOnly: ", err === nothing ? "builds" : message(diagnostic(err)))
b = build(fed(PinnedProbed{FloatOnly{Float64}}(), :q); activations = (Float64, ProbeDual))
println("pinned FloatOnly: ", b isa Build, " ", activation(b, ProbeDual).layout.root_inputs)
# A constructor that takes any scalar.
struct AnyScalar{T}
    v::T
end
b = build(fed(Probed{AnyScalar{Float64}}(), :q); activations = (Float64, ProbeDual))
println("AnyScalar: ", activation(b, ProbeDual).layout.root_inputs)
# A part's constructor throwing: the frame names the whole cell type.
err = failure(() -> build(fed(Probed{Tuple{Float64,FloatOnly{Float64}}}(), :q); activations = (Float64, ProbeDual)))
println("nested FloatOnly: ", message(diagnostic(err)))
