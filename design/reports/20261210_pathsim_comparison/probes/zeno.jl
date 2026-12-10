using Redstone
import Redstone: AbstractComponent, x_init, m_init, y_types, y_state, x_deriv, state_events, StateEvent, Simulation, Group, Absolute, BS3, init!, run!, state, modes, warnings, checkpoint, restore!, trace, replay!, step!
import Redstone.Library: Integrator, GaussianWhiteNoise
struct Zeno <: AbstractComponent; strict::Bool; end
x_init(::Zeno) = (x = 1.0, v = 0.0); m_init(::Zeno) = (n = 0,); y_types(::Zeno) = Float64; y_state(::Zeno, (; x)) = x.x
x_deriv(::Zeno, (; x)) = (x = x.v, v = -9.81)
gz(z::Zeno, (; x)) = z.strict ? prevfloat(0.0) - x.x : -x.x
hz(::Zeno, (; x, m)) = (x = (x = abs(x.x), v = -0.5x.v), m = (n = m.n + 1,))
state_events(::Zeno) = (hit = StateEvent(gz, hz),)
for strict in (false, true), kw in ((;), (; h_min = 1//10^6, algorithm = BS3()))
    s = Simulation(Zeno(strict); Δt_frame = 1//100, kw...); init!(s); run!(s; t_end = 5.0)
    println("strict=$strict ", isempty(kw) ? "RK4" : "BS3", " x(5) = ", state(s, "").x, " bounces ", modes(s, "").n, " warnings ", length(warnings(s)))
end
noisy() = Group((n = GaussianWhiteNoise(; seed = 3, σ = 1.0), i = Integrator()); local_wires = ("n/y" => "i/u",), sample_times = (n = Absolute(1//100),))
s1 = Simulation(noisy(); Δt_frame = 1//100); init!(s1); run!(s1; t_end = 2.0)
s2 = Simulation(noisy(); Δt_frame = 1//100); init!(s2); run!(s2; t_end = 1.0); cp = checkpoint(s2)
s3 = Simulation(noisy(); Δt_frame = 1//100); restore!(s3, cp); run!(s3; t_end = 2.0)
println("unbroken ", state(s1, "i"), " restored ", state(s3, "i"), " equal ", state(s1, "i") === state(s3, "i"))
s4 = Simulation(noisy(); Δt_frame = 1//100); replay!(s4, trace(s1)); println("replayed equal ", state(s4, "i") === state(s1, "i"))
