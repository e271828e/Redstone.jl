# The patched chain on the D-503 cases and the frames' renderings.
using Redstone, StaticArrays, ForwardDiff
import Redstone: probe_value, synthesize_probe_value, AbstractComponent, x_init, u_types,
                 y_types, y_feedthrough, build, Group, activation, diagnostics, diagnostic,
                 message, DiagnosticError, Pinned, ProbeDual, Build, UserCodeFraming

failure(f) = try f(); nothing catch err; err end
fed(c, port) = Group((; c = c); input_wires = ("in" => "c/$port",))
struct Probed{P} <: AbstractComponent end
x_init(::Probed) = nothing
u_types(::Probed{P}) where {P} = (q = P,)
y_types(::Probed) = (s = Float64,)
y_feedthrough(::Probed, _) = (s = 1.0,)
values(P) = (b = build(fed(Probed{P}(), :q); activations = (Float64, ProbeDual));
             Tuple(last(only(activation(b, T).layout.root_inputs)) for T in (Float64, ProbeDual)))
show_failure(label, f) = (err = failure(f); println(label, ": ",
    err === nothing ? "builds" : err isa DiagnosticError ?
        join((string(nameof(typeof(d)), " ", message(d)) for d in (err isa DiagnosticError{<:Vector} ? diagnostics(err) : [diagnostic(err)])), "\n    ") : repr(err)))

# 1. The normalizing family with its default on the name.
struct RQ{T}
    w::T; x::T; y::T; z::T
    function RQ{T}(w, x, y, z) where {T}
        n = sqrt(w^2 + x^2 + y^2 + z^2)
        new{T}(w / n, x / n, y / n, z / n)
    end
end
RQ(w::T, x::T, y::T, z::T) where {T} = RQ{T}(w, x, y, z)
RQ() = RQ(0.0, 0.0, 0.0, 2.0)
println("RQ: ", values(RQ{Float64}))

# 2. Both: the type's own wins.
struct Both{T}; v::T; end
Both() = Both(1.0)
Both{Float64}() = Both(2.0)
println("Both: ", values(Both{Float64}))

# 3. Another parameterization out of the name: the fields build.
struct Bounded{T,L}; v::T; end
Bounded() = Bounded{Float64,1}(0.5)
println("Bounded{Float64,2}: ", values(Bounded{Float64,2}))
println("Bounded{Float64,1}: ", values(Bounded{Float64,1}))

# 4. Another parameterization out of the name, and the fields refused.
struct Strict{T,L}
    v::T
    Strict{T,L}(v) where {T,L} = v == L ? new{T,L}(v) : throw(ArgumentError("Strict{T,$L} takes $L"))
end
Strict() = Strict{Float64,1}(1.0)
show_failure("Strict{Float64,2}", () -> build(fed(Probed{Strict{Float64,2}}(), :q)))

# 5. The name's method throws.
struct Raising{T}; v::T; end
Raising() = Raising(sqrt(-1.0))
show_failure("Raising{Float64}", () -> build(fed(Probed{Raising{Float64}}(), :q)))
# ... at depth, and under a component's frame.
show_failure("Tuple{Float64,Raising}", () -> build(fed(Probed{Tuple{Float64,Raising{Float64}}}(), :q)))

# 6. R5's edge on the name: a vararg outer constructor.
struct Vec3{T}; a::T; b::T; c::T; end
Vec3(xs::Real...) = Vec3(promote(xs...)...)
show_failure("Vec3 (vararg)", () -> build(fed(Probed{Vec3{Float64}}(), :q)))
struct Vec3b{T}; a::T; b::T; c::T; end
Vec3b(xs::T...) where {T} = length(xs) == 3 ? Vec3b{T}(xs...) : Vec3b{T}(zero(T), zero(T), zero(T))
show_failure("Vec3b (vararg returning)", () -> build(fed(Probed{Vec3b{Float64}}(), :q)))

# 7. The lift frame's wording.
struct FloatOnly{T}
    v::T
    FloatOnly{T}(v) where {T} =
        T === Float64 ? new{T}(v) : throw(ArgumentError("FloatOnly takes Float64 alone"))
end
show_failure("lift", () -> build(fed(Probed{Tuple{Float64,FloatOnly{Float64}}}(), :q);
                                 activations = (Float64, ProbeDual)))
# 8. NamedTuple root input passes through NamedTuple().
println("NT: ", values(@NamedTuple{a::Float64, b::Float64}))
println("empty NT synth: ", synthesize_probe_value(@NamedTuple{}))
