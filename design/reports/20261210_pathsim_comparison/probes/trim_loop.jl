# The loop of PathSim's issue 242: a PI around x' = -x^2 + u, reference 1. Equilibrium x = 1, u = 1, Ki xi = 1.
using Redstone
import Redstone: AbstractComponent, x_init, u_types, y_types, y_state, y_feedthrough, x_deriv, Group, Simulation, trim!, TrimProblem, set, at, combine, reads, get_deriv, state
struct Sq <: AbstractComponent end
x_init(::Sq) = 0.2; u_types(::Sq) = Float64; y_types(::Sq) = Float64; y_state(::Sq, (; x)) = x; x_deriv(::Sq, (; x, u)) = -x^2 + u
struct PIc <: AbstractComponent end
x_init(::PIc) = 0.0; u_types(::PIc) = (ref = Float64, meas = Float64); y_types(::PIc) = Float64
y_feedthrough(::PIc, (; x, u)) = (u.ref - u.meas) + 2x; x_deriv(::PIc, (; u)) = u.ref - u.meas
g = Group((p = Sq(), c = PIc()); local_wires = ("c/y" => "p/u", "p/y" => "c/meas"), input_wires = ("ref" => "c/ref",), output_wires = ("p/y" => "y",))
s = Simulation(g; Δt_frame = 1//100)
prob = TrimProblem(guess = (x = 0.2, xi = 0.0), lower = (x = 0.0, xi = -10.0), upper = (x = 10.0, xi = 10.0),
    condition = d -> combine(at("p", set(x = d.x)), at("c", set(x = d.xi))),
    reads = reads(a = get_deriv("p"), b = get_deriv("c")), residuals = (r, d) -> (a = r.a, b = r.b), tolerances = (a = 1e-10, b = 1e-10))
try; r = trim!(s, prob; baseline = set(u = (ref = 1.0,))); println(r.converged, " ", r.solution, " ", r.n_evaluations) catch e; println(sprint(showerror, e)[1:min(end, 600)]); end
println(state(s, "p"), " ", state(s, "c"))
