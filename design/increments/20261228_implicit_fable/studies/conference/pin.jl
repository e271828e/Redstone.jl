# G. Who hides the time: a stiff lag forced by cos(3t) through each kind of feeder. Steps over 10 s at 1e-6, and the deployment's warnings.
using Redstone, ForwardDiff, Logging
import Redstone: Simulation, Deployment, Group, init!, run!, Rodas5P, DP5, AbstractComponent, x_init, u_types, x_deriv, y_state, y_types, latest, Library, Pinned, warnings
global_logger(NullLogger())
struct Lag <: AbstractComponent; λ::Float64; end
Redstone.x_init(::Lag) = 1.0; Redstone.u_types(::Lag) = (r = Float64, b = Float64); Redstone.y_types(::Lag) = Float64
Redstone.y_state(::Lag, (; x)) = x; Redstone.x_deriv(c::Lag, (; x, u)) = -c.λ * (x - u.r - u.b)
struct PinnedClock <: AbstractComponent end
Redstone.x_init(::PinnedClock) = nothing; Redstone.y_types(::PinnedClock) = Pinned{Float64}
Redstone.y_state(::PinnedClock, (; t)) = cos(3ForwardDiff.value(t))
struct OpenClock <: AbstractComponent end
Redstone.x_init(::OpenClock) = nothing; Redstone.y_types(::OpenClock) = Float64
Redstone.y_state(::OpenClock, (; t)) = cos(3t)
K = Library.Constant(0.0)
w = ("s/y" => "p/r", "k/y" => "p/b")
models = ("Source" => Group((s = Library.Source(t -> cos(3t)), k = K, p = Lag(1e4)); local_wires = w),
          "Source and a Step" => Group((s = Library.Source(t -> cos(3t)), k = Library.Step(t_step = 4.0, after = 0.5), p = Lag(1e4)); local_wires = w),
          "own component, unpinned" => Group((s = OpenClock(), k = K, p = Lag(1e4)); local_wires = w),
          "own component, pinned" => Group((s = PinnedClock(), k = K, p = Lag(1e4)); local_wires = w),
          "own, unpinned, then Freeze" => Group((s = OpenClock(), f = Library.Freeze{Float64}(), k = K, p = Lag(1e4)); local_wires = ("s/y" => "f/u", "f/y" => "p/r", "k/y" => "p/b")))
for (name, g) in models
    d = Deployment(g; h_max = 1, algorithm = Rodas5P(1e-6, 1e-9)); s = Simulation(g; h_max = 1, algorithm = Rodas5P(1e-6, 1e-9)); init!(s); run!(s; t_end = 10.0)
    println(rpad(name, 28), lpad(latest(s).boundary, 9), " steps   warnings: ", isempty(warnings(d)) ? "none" : join([string(nameof(typeof(x)), " at ", x.path) for x in warnings(d)], ", "))
end
