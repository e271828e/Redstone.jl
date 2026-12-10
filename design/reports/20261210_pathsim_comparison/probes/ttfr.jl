using Redstone
import Redstone: AbstractComponent, x_init, s_init, u_types, y_types, y_state, y_feedthrough, x_deriv, s_update, Absolute, Group, Simulation, init!, run!, set, state
struct Plant <: AbstractComponent end
x_init(::Plant) = (q = 0.0, v = 0.0); u_types(::Plant) = Float64; y_types(::Plant) = Float64
y_state(::Plant, (; x)) = x.q; x_deriv(::Plant, (; x, u)) = (q = x.v, v = -4x.q - 1.2x.v + u)
struct PI <: AbstractComponent end
s_init(::PI) = 0.0; u_types(::PI) = (ref = Float64, meas = Float64); y_types(::PI) = Float64
y_feedthrough(::PI, (; s, u)) = 3(u.ref - u.meas) + s; s_update(::PI, (; s, u, Δt)) = s + 2Δt * (u.ref - u.meas)
g = Group((plant = Plant(), ctl = PI()); local_wires = ("ctl/y" => "plant/u", "plant/y" => "ctl/meas"), input_wires = ("ref" => "ctl/ref",), output_wires = ("plant/y" => "y",), sample_times = (ctl = Absolute(1//50),))
s = Simulation(g; Δt_frame = 1//1000); init!(s, set(u = (ref = 1.0,))); run!(s; t_end = 1.0); println(state(s, "plant"))
