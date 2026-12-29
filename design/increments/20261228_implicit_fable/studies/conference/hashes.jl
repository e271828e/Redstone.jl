# The trajectories of the explicit methods, hashed: julia --startup-file=no --project=<tree>/test hashes.jl on two trees, and compare.
using Redstone, StaticArrays, LinearAlgebra
import Redstone: AbstractComponent, Model, RK4, Heun, BS3, DP5, StateEvent, x_init, m_init, s_init, u_types, y_types, y_state, x_deriv, s_update,
    state_events, Group, Absolute, init!, step!
struct Osc <: AbstractComponent end
x_init(::Osc) = SVector(1.0, 0.0); m_init(::Osc) = (n = 0,); u_types(::Osc) = Float64; y_types(::Osc) = Float64; y_state(::Osc, (; x)) = x[1]
x_deriv(::Osc, (; x, u, t)) = SVector(x[2], -9x[1] - 0.2x[2] * abs(x[2]) + u + 0.1sin(3t))
state_events(::Osc) = (low = StateEvent((_, (; x)) -> -x[1] - 0.3, (_, (; m)) -> (m = (n = m.n + 1,),); localized = true),)
struct Ctl <: AbstractComponent end
s_init(::Ctl) = 0.0; u_types(::Ctl) = Float64; y_types(::Ctl) = Float64; y_state(::Ctl, (; s)) = -s; s_update(::Ctl, (; s, u)) = 0.9s + 0.3u
struct Fast <: AbstractComponent; λ::Float64; end
x_init(::Fast) = 0.0; u_types(::Fast) = Float64; y_types(::Fast) = Float64; y_state(::Fast, (; x)) = x; x_deriv(c::Fast, (; x, u)) = c.λ * (u - x)
rig(λ) = Group((o = Osc(), c = Ctl(), f = Fast(λ)); sample_times = (c = Absolute(1//20),), local_wires = ("o/y" => "c/u", "c/y" => "f/u", "f/y" => "o/u"))
for λ in (5.0, 300.0), a in (RK4(), Heun(), BS3(), DP5(), BS3(1e-6, 1e-9), DP5(1e-8, 1e-11))
    m = Model(rig(λ); h_max = 1//200, algorithm = a); init!(m)
    h = foldl((h, _) -> (step!(m); hash((m.executor.clock.t, m.executor.xbuf...), h)), 1:2000; init = UInt(0))
    println(rpad(string(a), 44), λ, "  ", string(h; base = 16))
end
