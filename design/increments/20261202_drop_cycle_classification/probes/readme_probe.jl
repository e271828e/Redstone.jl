using Redstone
import Redstone: AbstractComponent, x_init, s_init, u_types, y_types,
    y_state, y_direct, x_deriv, s_update            # extended by components
import Redstone: Absolute, Group, Simulation, init!, run!, set, signal, state, build

struct Plant <: AbstractComponent
    ω::Float64
    ζ::Float64
end

x_init(::Plant) = (q = 0.0, v = 0.0)
u_types(::Plant) = Float64                           # one input `u`, declared bare
y_types(::Plant) = (y = Float64, power = Float64)

y_state(::Plant, (; x)) = (y = x.q,)                 # stage 1: state only
y_direct(::Plant, (; x, u)) = (power = u * x.v,)     # stage 2: reads inputs
x_deriv(p::Plant, (; x, u)) =
    (q = x.v, v = -p.ω^2 * x.q - 2p.ζ * p.ω * x.v + u)

struct PI <: AbstractComponent
    k_p::Float64
    k_i::Float64
end

s_init(::PI) = 0.0                                   # one state `s`, declared bare
u_types(::PI) = (ref = Float64, meas = Float64)
y_types(::PI) = Float64                              # one output `y`, declared bare

y_direct(c::PI, (; s, u)) = c.k_p * (u.ref - u.meas) + s
s_update(c::PI, (; s, u, Δt)) = s + c.k_i * Δt * (u.ref - u.meas)

loop(feedback) = Group((plant = Plant(2.0, 0.3), ctl = PI(3.0, 2.0));
    local_wires = ("ctl/y" => "plant/u", "plant/$feedback" => "ctl/meas"),
    input_wires = "ref" => "ctl/ref",
    output_wires = "plant/y" => "y",
    sample_times = (ctl = Absolute(1//50),))


try
    build(loop("power"))
catch err
    showerror(stdout, err)
end
println()
