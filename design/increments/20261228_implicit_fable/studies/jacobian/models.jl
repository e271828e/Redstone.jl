# Probe models. Include at top level: declarations in a local scope never reach the framework.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, RedstoneExamples
import Redstone: AbstractComponent, x_init, m_init, s_init, u_types, y_types, y_state, y_feedthrough, x_deriv,
    s_update, state_events, StateEvent, Group, Absolute, Relative, Simulation, Model, Deployment, build, init!, step!, run!,
    stage!, trim!, set, combine, at, linearize, taps, get_state, get_input, get_output, checkpoint, restore!, overlay!,
    ServiceDual, SERVICE_WIDTH, evaluate!, RK4, BS3, Pinned, activation
import Redstone.Library: Integrator, FirstOrderLag, LimitedIntegrator, LimitedDoubleIntegrator, PID, DiscretePID, StateSpace,
    TransferFunction, Relay, Comparator, Step, Sequence, Source, Constant, UnitDelay, Switch, Freeze, Junction, Fn, Pack, Unpack
import RedstoneExamples: Longitudinal, level_flight, pitch_hold, piloted, hand_flown, approach, autopilot, cruise

const ACT = (Float64, ServiceDual)

# --- a leaf whose derivative reads every kind of thing the nominal model can change
"""ẋ depends on a held discrete gain, a held Bool, an enum, a pinned continuous input, a walking root input, a mode and `t`."""
@enum Gear::Int32 LOW HIGH
struct Everything <: AbstractComponent end
x_init(::Everything) = (a = 0.3, v = SVector(0.1, -0.2))
m_init(::Everything) = (sector = 1, on = false)
u_types(::Everything) = (k = Float64, flag = Bool, gear = Gear, relay = Float64, ref = Float64, in = Float64)
y_types(::Everything) = (y = Float64,)
y_state(::Everything, (; x)) = (y = x.a * x.v[1],)
function x_deriv(::Everything, (; x, m, u, t))
    s = m.on ? 2.0 : 1.0
    g = u.gear == HIGH ? 3.0 : 0.5
    (a = -u.k^2 * x.a + s * x.v[1] * u.ref + sin(t) * x.a + u.in * x.v[2],
     v = SVector(-g * x.v[1] + (u.flag ? x.a : 0.0) + u.relay * x.v[2], -m.sector * x.v[2]^3 + cos(x.a) * u.relay - x.v[2]))
end
flip_guard(::Everything, (; x, t)) = t - 0.33
flip_handler(::Everything, (; m)) = (m = (sector = 4, on = true),)
state_events(::Everything) = (flip = StateEvent(flip_guard, flip_handler; localized = true),)

struct GearBox <: AbstractComponent end      # discrete, enum output
s_init(::GearBox) = 0
u_types(::GearBox) = (c = Float64,)          # a discrete reader: pins its root input
y_types(::GearBox) = (gear = Gear, high = Bool)
y_state(::GearBox, (; s)) = (gear = s >= 3 ? HIGH : LOW, high = s >= 2)
s_update(::GearBox, (; s, u)) = s + (u.c > 0 ? 1 : 0)

struct Sched <: AbstractComponent end        # discrete gain off the root input `gain`
s_init(::Sched) = nothing
u_types(::Sched) = (gain = Float64, y = Float64)
y_types(::Sched) = Float64
y_feedthrough(::Sched, (; u)) = u.gain + 0.1 * u.y

# A continuous reader of the pinned root input `gain`, so the pin's cell is read by the sweep
struct GainReader <: AbstractComponent end
x_init(::GainReader) = 1.0
u_types(::GainReader) = Float64
y_types(::GainReader) = Float64
y_state(::GainReader, (; x)) = x
x_deriv(::GainReader, (; x, u)) = -u * x^2

rig() = Group((; ev = Everything(), box = GearBox(), sched = Sched(), rdr = GainReader(),
                 step = Step(t_step = 0.2, before = 0.0, after = 1.0), lag = FirstOrderLag(τ = 0.1),
                 lim = LimitedIntegrator(lower = -0.05, upper = 0.05), relay = Relay(lower = 0.2, upper = 0.5, off = 0.7, on = -1.3),
                 ss = StateSpace(A = [-1.0 2 0 0; -2 -1 0 1; 0 0 -3 1; 0 0 -1 -3], B = [1.0; 0; 1; 0;;], C = [1.0 0 0 1]),
                 tf = TransferFunction(num = (1.0, 2.0), den = (1.0, 0.8, 4.0)), pid = PID(Kp = 2.0, Ki = 1.0, Kd = 0.2, u_min = -5.0, u_max = 5.0),
                 dpid = DiscretePID(Kp = 1.0, Ki = 0.5)),
              input_wires = ("gain" => ("sched/gain", "rdr/u"), "cmd" => "box/c", "ref" => ("ev/ref", "pid/r", "dpid/r"),
                             "wind" => "ev/in"),
              local_wires = ("step/y" => "lag/u", "lag/y" => "relay/u", "relay/y" => "ev/relay", "sched/y" => "ev/k",
                             "box/gear" => "ev/gear", "box/high" => "ev/flag", "ev/y" => "sched/y", "lag/y" => "lim/u",
                             "pid/u" => "tf/u", "tf/y" => "pid/y", "ss/y" => "dpid/y", "dpid/u" => "ss/u"),
              sample_times = (box = Absolute(1//20), sched = Absolute(1//10), dpid = Absolute(1//50)))
rig_init() = set(u = (gain = 0.4, cmd = 1.0, ref = 1.0, wind = 0.1))

# `ref` above is read by a discrete PID, so it is pinned; `wind` alone walks.

"""A run of the rig past two staged drains, many ticks and the events of four components."""
function rig_midrun(; algorithm = RK4(), t = 0.7)
    sim = Simulation(rig(); h_max = 1//200, algorithm)
    init!(sim, rig_init())
    step!(sim; t_until = 0.4)
    stage!(sim, "gain" => 0.9); stage!(sim, "wind" => 0.77); stage!(sim, "ref" => 1.6)
    step!(sim; t_until = t)
    sim
end

# --- the synthetic chain: N copies of a 2-state nonlinear cell, coupled to both neighbours
struct Cell <: AbstractComponent
    k::Float64
    c::Float64
end
x_init(::Cell) = (q = 0.1, v = 0.0)
u_types(::Cell) = (left = Float64, right = Float64)
y_types(::Cell) = Float64
y_state(::Cell, (; x)) = x.q
x_deriv(c::Cell, (; x, u)) =
    (q = x.v, v = -c.c * x.v + c.k * (u.left - 2x.q + u.right) - 0.5 * sin(x.q) - 0.1 * x.v * abs(x.v))
function chain(N; cell = i -> Cell(100.0 + i, 0.3))
    names = [Symbol(:c, i) for i in 1:N]
    children = NamedTuple{Tuple(names)}(Tuple(cell(i) for i in 1:N))
    wires = Pair{String,String}[]
    for i in 1:N
        i > 1 && push!(wires, "c$(i-1)/y" => "c$i/left")
        i < N && push!(wires, "c$(i+1)/y" => "c$i/right")
    end
    Group(children; local_wires = Tuple(wires), input_wires = ("a" => "c1/left", "b" => "c$N/right"))
end
chain_init() = set(u = (a = 0.5, b = -0.2))

# the cheapest right-hand side the library gives: a cascade of N lags
function lags(N)
    names = [Symbol(:l, i) for i in 1:N]
    Group(NamedTuple{Tuple(names)}(Tuple(FirstOrderLag(τ = 0.05 * i) for i in 1:N));
          local_wires = Tuple("l$i/y" => "l$(i+1)/u" for i in 1:N-1), input_wires = ("u" => "l1/u",))
end

# a trig-heavy wide leaf: 12 states in one component
struct Rigid <: AbstractComponent end
x_init(::Rigid) = (p = SVector(0.0, 0, 0), v = SVector(30.0, 1, 2), e = SVector(0.1, 0.05, 0.3), w = SVector(0.1, 0.2, 0.05))
u_types(::Rigid) = (F = SVector{3,Float64}, M = SVector{3,Float64})
y_types(::Rigid) = (p = SVector{3,Float64},)
y_state(::Rigid, (; x)) = (p = x.p,)
function x_deriv(::Rigid, (; x, u))
    (; v, e, w) = x
    sφ, cφ = sincos(e[1]); sθ, cθ = sincos(e[2]); sψ, cψ = sincos(e[3])
    Rx = SMatrix{3,3}(1.0, 0, 0, 0, cφ, sφ, 0, -sφ, cφ)
    Ry = SMatrix{3,3}(cθ, 0, -sθ, 0, 1.0, 0, sθ, 0, cθ)
    Rz = SMatrix{3,3}(cψ, sψ, 0, -sψ, cψ, 0, 0, 0, 1.0)
    R = Rz * Ry * Rx
    J = SVector(1.0, 2.0, 2.5)
    q̄ = 0.6 * norm(v)
    aero = -q̄ * SVector(0.02v[1], 0.3v[2], 0.4v[3])
    (p = R * v, v = u.F + aero - cross(w, v) + R' * SVector(0.0, 0, 9.81),
     e = SVector(w[1] + tan(e[2]) * (sφ * w[2] + cφ * w[3]), cφ * w[2] - sφ * w[3], (sφ * w[2] + cφ * w[3]) / cθ),
     w = (u.M - 0.5w - cross(w, J .* w)) ./ J)
end
rigid_init() = set(u = (F = SVector(3.0, 0, -9.0), M = SVector(0.0, 0.1, 0)))

"""Taps on every state leaf, in the flat order, and on every seedable scalar root input given."""
function all_state_taps(model; u = (;))
    structure, act = model.deployment.build.structure, model.executor.act
    pairs_ = Pair{Symbol,Any}[]
    for (ci, entry) in enumerate(structure.components)
        isempty(act.layout.xblocks[ci]) && continue
        for leaf in Redstone.leaf_names(typeof(act.decls[ci].x))
            push!(pairs_, Symbol(:x, length(pairs_) + 1) => get_state(entry.path, leaf))
        end
    end
    taps(x = (; pairs_...), u = u, y = (;))
end
reference_A(model) = linearize(model, all_state_taps(model)).A

"""name => () -> a `Simulation` at rest in mid-run."""
function trim_solution()
    sim = Simulation(Longitudinal(); h_max = 1//100)
    trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
end
function ran(root, condition; t = 0.5, kw...)
    sim = Simulation(build(root; activations = ACT); kw...)
    init!(sim, condition)
    step!(sim; t_until = t)
    sim
end
const SOL = get(ENV, "NO_TRIM", "") == "" ? trim_solution() : (θ = 0.0, δe = 0.0, δt = 0.5)
function piloted_midrun()
    sim = Simulation(build(piloted(SOL); activations = ACT); h_max = 1//400, Δt_base = 1//200)
    init!(sim, hand_flown(SOL))
    step!(sim; t_until = 0.5); stage!(sim, "δe_pilot" => SOL.δe - 0.02)
    step!(sim; t_until = 1.0); stage!(sim, "engage" => true)
    step!(sim; t_until = 1.7)
    sim
end
probe_models() = [
    "longitudinal"  => () -> ran(Longitudinal(), set(x = (V = 55.0, θ = SOL.θ), u = (δe = SOL.δe, δt = SOL.δt)); h_max = 1//100),
    "pitch_hold"    => () -> ran(pitch_hold(), combine(set(u = (θ_ref = SOL.θ + 0.05, δt = SOL.δt)), at("plant", set(x = (θ = SOL.θ,))),
                                     at("θ_ctl", set(x = (u_int = SOL.δe,)))); h_max = 1//200),
    "piloted"       => piloted_midrun,
    "rig"           => rig_midrun,
    "rigid"         => () -> ran(Rigid(), rigid_init(); h_max = 1//200),
    "chain4_8"      => () -> ran(chain(4), chain_init(); h_max = 1//200),
    "chain16_32"    => () -> ran(chain(16), chain_init(); h_max = 1//200),
    "chain50_100"   => () -> ran(chain(50), chain_init(); h_max = 1//200),
    "lags100"       => () -> ran(lags(100), set(u = (u = 1.0,)); h_max = 1//200),
]

# the chain with every cell of a type of its own, the worst case for compile time
struct TypedCell{I} <: AbstractComponent; k::Float64; c::Float64; end
x_init(::TypedCell) = (q = 0.1, v = 0.0)
u_types(::TypedCell) = (left = Float64, right = Float64)
y_types(::TypedCell) = Float64
y_state(::TypedCell, (; x)) = x.q
x_deriv(c::TypedCell, (; x, u)) =
    (q = x.v, v = -c.c * x.v + c.k * (u.left - 2x.q + u.right) - 0.5 * sin(x.q) - 0.1 * x.v * abs(x.v))
