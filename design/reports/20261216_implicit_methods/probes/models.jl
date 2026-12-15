# The hybrid model the probes share: a stiff nonlinear plant with a mode, a root
# input and a tick-held command.
struct Stiff <: AbstractComponent end
x_init(::Stiff) = (a = 0.3, b = 0.0); m_init(::Stiff) = (hot = false,)
u_types(::Stiff) = (u = Float64, g = Float64); y_types(::Stiff) = (a = Float64,)
y_state(::Stiff, (; x)) = (a = x.a,)
x_deriv(::Stiff, (; x, m, u)) = (λ = m.hot ? 5000.0 : 1000.0; (a = -λ * u.g * (x.a^3 - u.u), b = x.a - x.b * u.u))
hot_g(::Stiff, (; x)) = x.b - 0.2; hot_h(::Stiff, (; m)) = (m = (hot = true,),)
state_events(::Stiff) = (hot = StateEvent(hot_g, hot_h),)
struct Ctl <: AbstractComponent end
s_init(::Ctl) = (z = 0.5,); u_types(::Ctl) = (a = Float64,); y_types(::Ctl) = (u = Float64,)
y_state(::Ctl, (; s)) = (u = s.z,); s_update(::Ctl, (; s, u)) = (z = s.z + 0.05 * (1.0 - u.a),)
hyb() = Group((; p = Stiff(), c = Ctl()); local_wires = ("p/a" => "c/a", "c/u" => "p/u"),
              input_wires = ("g" => "p/g",), sample_times = (; c = R.Relative(1)))
mk(alg) = Model(hyb(); Δt_frame = 1//50, Δt_base = 1//50, h_min = proposes(alg) ? 1//10^9 : nothing, algorithm = alg)
const POINT = set(u = (g = 1.3,))
