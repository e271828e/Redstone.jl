# Check 6: allocation through `phase_bodies`, and a build under
# `(Float64, LinearizeDual)`, on a model whose ports carry a struct, a
# `FieldVector` and a static array, a root input among them.
# Run from a tree root with `julia --project=test s11_alloc.jl <tree>`.
module S11
const TREE = ARGS[1]
include(joinpath(TREE, "test", "repl.jl"))
using Test, BenchmarkTools
include(joinpath(TREE, "test", "utils.jl"))

println("tree: ", TREE)

# A normalizing struct holding a static array, and a normalizing FieldVector.
struct Att{T}
    q::SVector{4,T}
    w::T
    function Att{T}(q, w) where {T}
        new{T}(q / sqrt(sum(abs2, q)), w)
    end
end
Att(q::SVector{4,T}, w::T) where {T} = Att{T}(q, w)
struct Dir{T} <: FieldVector{3,T}
    a::T
    b::T
    c::T
    function Dir{T}(a, b, c) where {T}
        m = sqrt(a^2 + b^2 + c^2)
        new{T}(a / m, b / m, c / m)
    end
end
Dir(a::T, b::T, c::T) where {T} = Dir{T}(a, b, c)
StaticArrays.similar_type(::Type{<:Dir}, ::Type{T}, ::Size{(3,)}) where {T} = Dir{T}
probe_value(::Type{Att{Float64}}) = Att(SVector(1.0, 0.0, 0.0, 0.0), 0.0)
probe_value(::Type{Dir{Float64}}) = Dir(1.0, 0.0, 0.0)

struct Source3 <: AbstractComponent end
x_init(::Source3) = (r = SVector(1.0, 2.0, 3.0, 4.0),)
y_types(::Source3) = (att = Att{Float64}, dir = Dir{Float64}, v = SVector{3,Float64})
y_state(::Source3, (; x)) = (att = Att(x.r, x.r[1]), dir = Dir(x.r[1], x.r[2], x.r[3]),
                             v = SVector(x.r[2], x.r[3], x.r[4]))
x_deriv(::Source3, (; x)) = (r = 0.01 * SVector(-x.r[2], x.r[1], -x.r[4], x.r[3]),)

struct Sink3 <: AbstractComponent end
x_init(::Sink3) = (s = SVector(0.0, 0.0, 0.0),)
u_types(::Sink3) = (att = Att{Float64}, dir = Dir{Float64}, v = SVector{3,Float64},
                    cmd = Att{Float64})
y_types(::Sink3) = (y = Float64,)
y_state(::Sink3, (; x)) = (y = x.s[1],)
x_deriv(::Sink3, (; x, u)) =
    (s = SVector(u.att.q[1] * u.dir[1] + u.cmd.q[2] - x.s[1], tanh(u.v[2]) - x.s[2], tanh(u.att.w) + u.dir.b - x.s[3]),)

graph = Group((; src = Source3(), snk = Sink3());
              local_wires = ("src/att" => "snk/att", "src/dir" => "snk/dir", "src/v" => "snk/v"),
              input_wires = ("cmd" => "snk/cmd",))

println("\n--- build at (Float64, LinearizeDual)")
b = build(graph; activations = (Float64, LinearizeDual))
for T in (Float64, LinearizeDual)
    act = activation(b, T)
    println("  ", T === Float64 ? "Float64" : "LinearizeDual", ": root input ",
            only(act.layout.root_inputs))
end

const BLOCKS = (:sweep_1, :sweep_2, :rhs, :ticks)
for T in (Float64, LinearizeDual)
    println("\n--- phase_bodies at ", T === Float64 ? "Float64" : "LinearizeDual")
    model = Model(graph, T; Δt_frame = 1 // 10)
    init!(model, set(u = (cmd = Att{T}(SVector{4,T}(1, 0, 0, 0), T(0)),)))
    bodies = phase_bodies(model)
    for name in BLOCKS
        body = bodies[name]
        body(); body(0)
        println("  ", rpad(name, 8), " body() ", @ballocated($body()), " B, body(1) ",
                @ballocated($body(1)), " B")
    end
    h = T(1 // 100)
    integrate!(model, h)
    println("  integrate! ", @ballocated(integrate!($model, $h)), " B")
end
end
