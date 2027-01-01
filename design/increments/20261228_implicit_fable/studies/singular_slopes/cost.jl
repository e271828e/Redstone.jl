# One process of the cost of `nansafe_mode`, which `cost.py` runs many of. A row is a model, a
# measure and its time in ns, the least of its batches, and the last column tells two runs apart.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Printf
import Redstone: Model, Group, Library, init!, step!, linearize, taps, get_state, flow_jacobian!, AbstractComponent,
    Rodas5P, BS3, x_init, x_deriv, y_state, y_types, u_types
const MODE = ForwardDiff.NANSAFE_MODE_ENABLED ? "on" : "off"

struct Small <: AbstractComponent end            # four states, a lag behind a speed
Redstone.x_init(::Small) = (v = SVector(1.0, 0.2, 0.1), lag = 0.0)
Redstone.y_types(::Small) = Float64
Redstone.y_state(::Small, (; x)) = x.lag
Redstone.x_deriv(::Small, (; x, t)) = (V = norm(x.v); (v = SVector(sin(t), 0.0, 0.1) - V * x.v, lag = (V - x.lag) / 1e-3))

struct Vehicle <: AbstractComponent end          # thirteen states in one component, a dense Jacobian
Redstone.x_init(::Vehicle) = (r = SVector(1.0, 2, 3), v = SVector(10.0, 1, 2), q = SVector(1.0, 0, 0, 0), ω = SVector(0.1, 0.2, 0.3))
Redstone.y_types(::Vehicle) = (V = Float64,)
Redstone.y_state(::Vehicle, (; x)) = (V = norm(x.v),)
function Redstone.x_deriv(::Vehicle, (; x, y, t))
    α = atan(x.v[3], x.v[1]); F = SVector(-0.02y.V^2, sin(t) * x.v[2], -5α * y.V); q = x.q; w = x.ω
    (r = x.v + cross(w, x.r), v = F - cross(w, x.v),
     q = 0.5SVector(-q[2]*w[1]-q[3]*w[2]-q[4]*w[3], q[1]*w[1]+q[3]*w[3]-q[4]*w[2], q[1]*w[2]-q[2]*w[3]+q[4]*w[1], q[1]*w[3]+q[2]*w[2]-q[3]*w[1]),
     ω = -0.1w - cross(w, w .* SVector(1.0, 2, 3)) + SVector(α, 0.0, 0.0))
end

struct Node <: AbstractComponent end             # forty of them in a chain, a sparse Jacobian
Redstone.x_init(::Node) = 300.0
Redstone.u_types(::Node) = (l = Float64, r = Float64)
Redstone.y_types(::Node) = (T = Float64,)
Redstone.y_state(::Node, (; x)) = (T = x,)
Redstone.x_deriv(::Node, (; x, u)) = 2000.0 * (u.l - 2x + u.r) - 1e-8 * x^4 + sin(x)
function chain(n)
    names = [Symbol("n", i) for i in 1:n]
    links = [["n$i/T" => "n$(i+1)/l", "n$(i+1)/T" => "n$i/r"] for i in 1:n-1]
    Group(NamedTuple{(names..., :src)}((ntuple(_ -> Node(), n)..., Library.Constant(350.0)));
          local_wires = vcat(["src/y" => "n1/l", "src/y" => "n$n/r"], links...))
end

batch(f, n) = @elapsed(for _ in 1:n; f(); end)
"""The least time of a call over 60 batches of about 2 ms, in ns."""
function least(f)
    f(); n = 1
    while batch(f, n) < 2e-3; n *= 2; end
    minimum(batch(f, n) for _ in 1:60) / n * 1e9
end
const STEPS = 20
flight!(m) = (init!(m); for _ in 1:STEPS; step!(m); end; m)
row(name, what, ns, tell) = (@printf("%s %s %s %.2f %s\n", MODE, name, what, ns, tell); flush(stdout))
const STATES = (small = (; lag = get_state("c", :lag)), vehicle = (; (Symbol(:ω, i) => get_state("c", "ω[$i]") for i in 1:3)...),
                chain40 = (; (Symbol(:n, i) => get_state("n$i") for i in 1:8)...))
for (name, root) in (("small", () -> Group((; c = Small()))), ("vehicle", () -> Group((; c = Vehicle()))), ("chain40", () -> chain(40)))
    implicit, explicit = (Model(root(); h_max = 1//100, algorithm) for algorithm in (Rodas5P(), BS3()))
    flight!(implicit); J, e = implicit.stepper.jacobian, implicit.executor
    row(name, "jacobian", least(() -> flow_jacobian!(J, e)), hash(J.by_state .+ 0.0))
    row(name, "run", least(() -> flight!(implicit)) / STEPS, hash(implicit.executor.xbuf))
    row(name, "control", least(() -> flight!(explicit)) / STEPS, hash(explicit.executor.xbuf))
    row(name, "linearize", least(() -> linearize(implicit, taps(x = STATES[Symbol(name)], u = (;), y = (;)))), "-")
end
