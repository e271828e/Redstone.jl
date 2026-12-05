# p06: what one seeded write allocates, on a matrix root input's component and
# a scalar root input, at `LinearizeDual`. Runs on master and on the prototype:
#   JULIA_LOAD_PATH="@" julia --startup-file=no --project=test <this file> <label>
using Redstone, StaticArrays, ForwardDiff, BenchmarkTools
import Redstone: Group, Simulation, taps, get_input_face, get_output, reads, gather, series, init!, run!
import Redstone: _resolve_taps, _seed_site!, _seed, LinearizeDual, Model

struct MatrixUser <: Redstone.AbstractComponent end
Redstone.x_init(::MatrixUser) = (q = 0.0,)
Redstone.u_types(::MatrixUser) = (w = SMatrix{2,2,Float64,4}, s = Float64)
Redstone.y_types(::MatrixUser) = (q = Float64,)
Redstone.y_state(::MatrixUser, (; x)) = (q = x.q,)
Redstone.x_deriv(::MatrixUser, (; x, u)) = (q = 2.0 * u.w[1, 2] + u.s - x.q,)

model = Group((; c = MatrixUser()); input_wires = ("w" => "c/w", "s" => "c/s"))
dual = Model(model, LinearizeDual; Δt_frame = 1//10)
build = dual.deployment.build
_, (component, scalar), _ = _resolve_taps(taps(u = (a = get_input_face("w[1,2]"), b = get_input_face(:s))),
                                          build, LinearizeDual)
seed = _seed(LinearizeDual, 1.5, 1)
exec = dual.exec
_seed_site!(exec, component, seed); _seed_site!(exec, scalar, seed)
println(rpad(ARGS[1], 10), " component seed ", @ballocated(_seed_site!($exec, $component, $seed)), " B, ",
        round(@belapsed(_seed_site!($exec, $component, $seed)) * 1e9; digits = 2), " ns;  scalar seed ",
        @ballocated(_seed_site!($exec, $scalar, $seed)), " B, ",
        round(@belapsed(_seed_site!($exec, $scalar, $seed)) * 1e9; digits = 2), " ns;  site ", typeof(component))
