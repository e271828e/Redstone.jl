# models.jl: the measured models. A component family is defined by name, so that `distinct` gets one type per instance.
using StaticArrays, LinearAlgebra
import Redstone: AbstractComponent, x_init, s_init, m_init, u_types, y_types, y_state, y_feedthrough,
    x_deriv, s_update, x_projection, state_events, StateEvent, Group, Absolute, Simulation, Model,
    build, init!, run!, frame!, set

# The trees before D-566 read the policy off the guard's return type and take no keyword.
state_event(guard, handler; localized) =
    hasfield(StateEvent, :localized) ? StateEvent(guard, handler; localized) : StateEvent(guard, handler)

const V3 = SVector{3,Float64}
const M3 = SMatrix{3,3,Float64,9}

function rotmat(q)
    w, x, y, z = q
    @SMatrix [1-2(y^2+z^2)  2(x*y-w*z)   2(x*z+w*y);
              2(x*y+w*z)   1-2(x^2+z^2) 2(y*z-w*x);
              2(x*z-w*y)   2(y*z+w*x)   1-2(x^2+y^2)]
end

# A rigid body's attitude: quaternion kinematics and Euler's equations.
function define_body(name::Symbol)
    @eval begin
        struct $name <: AbstractComponent
            J::M3
            Jinv::M3
        end
        $name() = (J = M3(2.0, 0.1, 0.0, 0.1, 3.0, 0.0, 0.0, 0.0, 4.0); $name(J, inv(J)))
        x_init(::$name) = (q = SVector(1.0, 0.0, 0.0, 0.0), ω = V3(0.1, 0.2, 0.3))
        u_types(::$name) = (M = V3,)
        y_types(::$name) = (R = M3, ω = V3, h = V3, KE = Float64, P = Float64)
        y_state(b::$name, (; x)) = (R = rotmat(x.q), ω = x.ω, h = b.J * x.ω, KE = 0.5 * dot(x.ω, b.J * x.ω))
        y_feedthrough(::$name, (; x, u)) = (P = dot(u.M, x.ω),)
        function x_deriv(b::$name, (; x, u, y))
            ω = x.ω
            Ω = @SMatrix [0 -ω[1] -ω[2] -ω[3]; ω[1] 0 ω[3] -ω[2];
                          ω[2] -ω[3] 0 ω[1]; ω[3] ω[2] -ω[1] 0]
            (q = 0.5 * Ω * x.q, ω = b.Jinv * (u.M - cross(ω, y.h)))
        end
        x_projection(::$name, x) = (q = x.q / norm(x.q), ω = x.ω)
    end
end

# A discrete rate controller with an integrator and a damping term.
function define_controller(name::Symbol)
    @eval begin
        struct $name <: AbstractComponent
            K_p::M3
            k_i::Float64
            k_d::Float64
        end
        $name() = $name(M3(4.0, 0.2, 0.0, 0.2, 5.0, 0.0, 0.0, 0.0, 6.0), 0.5, 0.1)
        s_init(::$name) = (integral = V3(0.0, 0.0, 0.0),)
        u_types(::$name) = (rate_ref = V3, ω = V3, R = M3)
        y_types(::$name) = (M = V3,)
        y_feedthrough(c::$name, (; s, u)) =
            (M = c.K_p * (u.rate_ref - u.ω) + s.integral - c.k_d * (u.R' * (u.R * u.ω)),)
        s_update(c::$name, (; s, u, Δt)) = (integral = s.integral + c.k_i * Δt * (u.rate_ref - u.ω),)
    end
end

struct Damper <: AbstractComponent; c::Float64; end
x_init(::Damper) = nothing
u_types(::Damper) = (R = M3, ω = V3)
y_types(::Damper) = (M = V3,)
y_feedthrough(d::Damper, (; u)) = (M = -d.c * (u.R' * (u.R * u.ω)),)

struct Plant <: AbstractComponent; ω::Float64; ζ::Float64; end
x_init(::Plant) = (q = 0.0, v = 0.0)
u_types(::Plant) = (u = Float64,)
y_types(::Plant) = (y = Float64, power = Float64)
y_state(::Plant, (; x)) = (y = x.q,)
y_feedthrough(::Plant, (; x, u)) = (power = u.u * x.v,)
x_deriv(p::Plant, (; x, u)) = (q = x.v, v = -p.ω^2 * x.q - 2p.ζ * p.ω * x.v + u.u)

struct PI <: AbstractComponent; k_p::Float64; k_i::Float64; end
s_init(::PI) = (integral = 0.0,)
u_types(::PI) = (ref = Float64, y = Float64)
y_types(::PI) = (u = Float64,)
y_feedthrough(c::PI, (; s, u)) = (u = c.k_p * (u.ref - u.y) + s.integral,)
s_update(c::PI, (; s, u, Δt)) = (integral = s.integral + c.k_i * Δt * (u.ref - u.y),)

define_body(:Body); define_controller(:Controller)
for k in 1:32; define_body(Symbol(:Body, k)); define_controller(Symbol(:Controller, k)); end

attitude_loop(body, controller) = Group((body = body, ctl = controller);
    local_wires = ("ctl/M" => "body/M", "body/ω" => "ctl/ω", "body/R" => "ctl/R"),
    input_wires = ("rate_ref" => "ctl/rate_ref",), output_wires = ("body/KE" => "KE",),
    sample_times = (ctl = Absolute(1//50),))
damped_body() = Group((body = Body(), damper = Damper(0.4));
    local_wires = ("damper/M" => "body/M", "body/ω" => "damper/ω", "body/R" => "damper/R"),
    output_wires = ("body/KE" => "KE",))
scalar_loop() = Group((plant = Plant(2.0, 0.3), ctl = PI(3.0, 2.0));
    local_wires = ("ctl/u" => "plant/u", "plant/y" => "ctl/y"),
    input_wires = ("ref" => "ctl/ref",), output_wires = ("plant/y" => "y",),
    sample_times = (ctl = Absolute(1//50),))
attitude_loops(loops) = Group((; (Symbol(:m, i) => loop for (i, loop) in pairs(loops))...);
    input_wires = ("rate_ref" => Tuple("m$i/rate_ref" for i in eachindex(loops)),))

# `aircraft.jl` adds `:aircraft` to the three functions below.
model(scenario::Symbol) = model(Val(scenario))
model(::Val{:small}) =                          # 10 components of 5 types
    Group((a1 = attitude_loop(Body(), Controller()), a2 = attitude_loop(Body(), Controller()),
           d1 = damped_body(), d2 = damped_body(), l1 = scalar_loop());
          input_wires = ("rate_ref" => ("a1/rate_ref", "a2/rate_ref"), "ref" => "l1/ref"))
model(::Val{:repeated}) =                       # 128 components of 2 types
    attitude_loops([attitude_loop(Body(), Controller()) for _ in 1:64])
model(::Val{:distinct}) =                       # 64 components of 64 types
    attitude_loops([attitude_loop(getfield(Main, Symbol(:Body, k))(), getfield(Main, Symbol(:Controller, k))()) for k in 1:32])

start(scenario::Symbol) = start(Val(scenario))
start(::Val{:small}) = set(u = (rate_ref = V3(0.0, 0.0, 0.1), ref = 1.0))
start(::Val) = set(u = (rate_ref = V3(0.0, 0.0, 0.1),))

rates(scenario::Symbol) = rates(Val(scenario))
rates(::Val) = (Δt_frame = 1//1000,)

# A ring of `n` cheap components, each of its own type.
struct Cheap{K} <: AbstractComponent end
x_init(::Cheap{K}) where {K} = (q = K * 0.001,)
u_types(::Cheap) = (u = Float64,)
y_types(::Cheap) = (q = Float64,)
y_state(::Cheap, (; x)) = (q = x.q,)
x_deriv(::Cheap{K}, (; x, u)) where {K} = (q = u.u - 0.1K * x.q,)
cheap(n) = Group((; (Symbol(:c, i) => Cheap{i}() for i in 1:n)...);
                 local_wires = Tuple("c$i/q" => "c$(mod1(i + 1, n))/u" for i in 1:n))

# `n` units of two, a sawtooth with a localized event and a plain event that watches it.
struct Saw <: AbstractComponent; rate::Float64; end
x_init(::Saw) = (q = 0.0,)
y_types(::Saw) = (q = Float64,)
y_state(::Saw, (; x)) = (q = x.q,)
x_deriv(s::Saw, _) = (q = s.rate,)
saw_guard(::Saw, (; x)) = x.q - 1.0
saw_handler(::Saw, (; x)) = (x = (q = x.q - 1.0,),)
state_events(::Saw) = (wrap = state_event(saw_guard, saw_handler; localized = true),)
struct Watch <: AbstractComponent; level::Float64; end
x_init(::Watch) = nothing
m_init(::Watch) = (n = 0, t = 0.0)
u_types(::Watch) = (sig = Float64,)
y_types(::Watch) = (n = Int,)
y_state(::Watch, (; m)) = (n = m.n,)
watch_guard(w::Watch, (; u)) = u.sig ≥ w.level
watch_handler(::Watch, (; m, t)) = (m = (n = m.n + 1, t = t),)
state_events(::Watch) = (cross = state_event(watch_guard, watch_handler; localized = false),)
event_units(n) = Group((; (Symbol(:u, i) => Group((saw = Saw(1.0 + i / 7), w = Watch(0.5)); local_wires = ("saw/q" => "w/sig",)) for i in 1:n)...))
