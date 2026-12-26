# The models and the recording hooks the two probes share.
using Redstone
import Redstone: AbstractComponent, FrameHooks, frame_top!, settled!, frame!, Model, BS3, Absolute, Group,
    StateEvent, x_init, m_init, s_init, y_types, u_types, y_state, x_deriv, s_update, state_events, state, modes, ChatteringBudget

# nonlinear oscillator driven by a held discrete output, with a localized relay on its velocity
struct VdP <: AbstractComponent end
x_init(::VdP) = (p = 1.0, v = 0.0)
m_init(::VdP) = (count = 0,)
u_types(::VdP) = (f = Float64,)
y_types(::VdP) = (p = Float64,)
y_state(::VdP, (; x)) = (p = x.p,)
x_deriv(::VdP, (; x, u)) = (p = x.v, v = 2 * (1 - x.p^2) * x.v - x.p + u.f)
vg(::VdP, (; x)) = x.p - 0.5
vh(::VdP, (; m)) = (m = (count = m.count + 1,),)
state_events(::VdP) = (up = StateEvent(vg, vh; localized = true),)

struct Ctl <: AbstractComponent end
s_init(::Ctl) = 0.0
u_types(::Ctl) = (p = Float64,)
y_types(::Ctl) = (f = Float64,)
y_state(::Ctl, (; s)) = (f = s,)
s_update(::Ctl, (; u)) = -0.3 * u.p

# relay: state driven +-1 between thresholds +-w, each switch localized
struct Relay <: AbstractComponent; w::Float64; end
x_init(::Relay) = (q = 0.0,)
m_init(::Relay) = (dir = 1.0, count = 0)
y_types(::Relay) = (q = Float64,)
y_state(::Relay, (; x)) = (q = x.q,)
x_deriv(::Relay, (; x, m)) = (q = m.dir,)
hi(c::Relay, (; x, m)) = m.dir > 0 ? x.q - c.w : -one(x.q)
lo(c::Relay, (; x, m)) = m.dir < 0 ? -x.q - c.w : -one(x.q)
hh(::Relay, (; m)) = (m = (dir = -1.0, count = m.count + 1),)
lh(::Relay, (; m)) = (m = (dir = 1.0, count = m.count + 1),)
state_events(::Relay) = (hi = StateEvent(hi, hh; localized = true), lo = StateEvent(lo, lh; localized = true))

mutable struct Rec{M,F} <: FrameHooks
    model::M; read::F; stop::Float64; log::Vector{Any}
end
frame_top!(::Rec) = false
settled!(h::Rec) = (t = h.model.exec.clock.t; push!(h.log, (t, h.read(h.model))); t ≥ h.stop)

function fly(make, read; stop = 6.0, kw...)
    model = Model(make(); kw...)
    hooks = Rec(model, read, stop, Any[])
    Redstone.init!(model; hooks)
    k = 0
    while model.exec.clock.t < stop
        k += 1
        frame!(model, k, hooks) && break
    end
    model, hooks.log
end
loop(dt) = () -> Group((; c = VdP(), k = Ctl()); local_wires = ("c/p" => "k/p", "k/f" => "c/f"), sample_times = (; k = Absolute(dt)))
osc() = Group((; c = VdP(), k = Redstone.Library.Constant(0.0)); local_wires = ("k/y" => "c/f",))
