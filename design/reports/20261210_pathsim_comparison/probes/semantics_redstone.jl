# Redstone on the points semantics_pathsim.py probes. julia --startup-file=no --project=<Redstone.jl>
using Redstone, StaticArrays, LinearAlgebra
import Redstone: AbstractComponent, x_init, m_init, s_init, u_types, y_types, y_state, y_feedthrough, x_deriv, s_update, state_events, StateEvent
import Redstone: Absolute, Group, Simulation, RK4, BS3, init!, run!, set, state, modes, signal, build, checkpoint, restore!, trace, replay!, logged, linearize, taps, get_state, get_input_face, get_output, termination
import Redstone.Library: Integrator, GaussianWhiteNoise
head(s) = println("\n## ", s)
attempt(f) = try f() catch e; println(first(replace(sprint(showerror, e), '\n' => ' '), 420)) end

head("a. y = x u in the loop u = 1 + y")
struct XU <: AbstractComponent end
x_init(::XU) = 0.0; u_types(::XU) = Float64; y_types(::XU) = Float64
y_feedthrough(::XU, (; x, u)) = x * u; x_deriv(::XU, _) = 1.0
struct Inc <: AbstractComponent end
x_init(::Inc) = nothing; u_types(::Inc) = Float64; y_types(::Inc) = Float64; y_feedthrough(::Inc, (; u)) = 1 + u
attempt(() -> build(Group((p = XU(), i = Inc()); local_wires = ("p/y" => "i/u", "i/y" => "p/u"))))

head("b. an event enabled by another event")
struct Casc <: AbstractComponent end
x_init(::Casc) = nothing; m_init(::Casc) = (a = false, tb = NaN); y_types(::Casc) = Float64; y_state(::Casc, (; m)) = m.tb
ga(::Casc, (; t)) = t - 1.0;  ha(::Casc, (; m)) = (m = merge(m, (a = true,)),)
gb(::Casc, (; m)) = m.a;      hb(::Casc, (; m, t)) = (m = merge(m, (tb = t,)),)
state_events(::Casc) = (A = StateEvent(ga, ha), B = StateEvent(gb, hb))
attempt() do; s = Simulation(Casc(); Δt_frame = 1//100); init!(s); run!(s; t_end = 3.0); println(modes(s, "")); end

head("c/d. two sources on one input; an input left open; a misspelled port; a component not listed")
one_in() = Inc()
struct K <: AbstractComponent end
x_init(::K) = nothing; y_types(::K) = Float64; y_state(::K, _) = 1.0
attempt(() -> build(Group((a = K(), b = K(), g = Inc()); local_wires = ("a/y" => "g/u", "b/y" => "g/u"))))
attempt(() -> build(Group((g = Inc(),))))
attempt(() -> build(Group((a = K(), g = Inc()); local_wires = ("a/oot" => "g/u",))))
attempt(() -> build(Group((a = K(),); local_wires = ("a/y" => "g/u",))))

head("e. the clock")
for (h, T) in ((1//1000, 10.0), (1//10, 1000.0), (1//1000, 100.0))
    s = Simulation(Integrator(); Δt_frame = h); init!(s, set(u = (u = 1.0,)); log = false, trace = false); run!(s; t_end = T)
    println("h=$h T=$T: end=", Redstone.latest(s).t)
end

head("h. localization: falling ball, t* = sqrt(2h/g)")
struct Ball <: AbstractComponent; bounce::Bool; end
x_init(::Ball) = (x = 1.0, v = 0.0); m_init(::Ball) = (t = NaN, n = 0); y_types(::Ball) = Float64; y_state(::Ball, (; x)) = x.x
x_deriv(::Ball, (; x)) = (x = x.v, v = -9.81)
gball(::Ball, (; x)) = -x.x
hball(b::Ball, (; x, m, t)) = b.bounce ? (x = (x = abs(x.x), v = -x.v), m = (t = t, n = m.n + 1)) : (m = (t = t, n = m.n + 1),)
state_events(::Ball) = (hit = StateEvent(gball, hball),)
for h in (1//100, 1//10)
    s = Simulation(Ball(false); Δt_frame = h); init!(s); run!(s; t_end = 0.6); println("h=$h: error ", modes(s, "").t - sqrt(2 / 9.81))
end
for h in (1//100, 1//10)
    s = Simulation(Ball(true); Δt_frame = h); init!(s); run!(s; t_end = 5.0); x = state(s, "")
    println("bounce h=$h: bounces ", modes(s, "").n, " energy/initial ", (x.v^2 / 2 + 9.81x.x) / 9.81)
end

head("i. Jacobian: sin(50x) + x^3 at 0.3")
struct J <: AbstractComponent end
x_init(::J) = (x = 0.3,); u_types(::J) = Float64; y_types(::J) = Float64; y_state(::J, (; x)) = x.x; x_deriv(::J, (; x, u)) = (x = sin(50x.x) + x.x^3 + u,)
attempt() do; s = Simulation(J(); Δt_frame = 1//100); init!(s, set(u = (u = 0.0,)))
    L = linearize(s, taps(x = (x = get_state("", :x),), u = (u = get_input_face(:u),), y = (y = get_output("", :y),)))
    e = 50cos(15.0) + 3 * 0.09; println("A = ", L.A, " rel err ", abs(L.A[1] / e - 1)); end

head("m. a nonfinite state")
struct Pole <: AbstractComponent end
x_init(::Pole) = 1.0; y_types(::Pole) = Float64; y_state(::Pole, (; x)) = x; x_deriv(::Pole, (; x)) = x^2
attempt() do; s = Simulation(Pole(); Δt_frame = 1//100); init!(s); run!(s; t_end = 2.0); println(termination(s)); end

head("n. a shape error")
struct Bad <: AbstractComponent end
x_init(::Bad) = (a = 0.0, b = 0.0); y_types(::Bad) = Float64; y_state(::Bad, (; x)) = x.a; x_deriv(::Bad, (; x)) = (a = x.b,)
attempt(() -> (build(Bad()); println("built")))
head("o. the ball with restitution 0.5 whose handler writes x = 0 exactly (zeno.jl has the abs(x) form)")
struct Zeno <: AbstractComponent end
x_init(::Zeno) = (x = 1.0, v = 0.0); m_init(::Zeno) = (n = 0,); y_types(::Zeno) = Float64; y_state(::Zeno, (; x)) = x.x
x_deriv(::Zeno, (; x)) = (x = x.v, v = -9.81); gz(::Zeno, (; x)) = -x.x
hz(::Zeno, (; x, m)) = (x = (x = 0.0, v = -0.5x.v), m = (n = m.n + 1,))
state_events(::Zeno) = (hit = StateEvent(gz, hz),)
attempt() do; s = Simulation(Zeno(); Δt_frame = 1//100); init!(s); run!(s; t_end = 5.0); println("x ", state(s, ""), " n ", modes(s, "")); end
