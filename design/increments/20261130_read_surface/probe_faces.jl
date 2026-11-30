# A session probe of 2026-11-29, read-only, against the tip 48833670.
# Run from the repository root: julia --project=docs design/increments/20261130_read_surface/probe_faces.jl
# What port and the three table selectors accept on a nested loop, and get_face on an input face.

using Redstone
import Redstone: AbstractComponent, x_init, s_init, u_types, y_types, y_state, y_direct, x_deriv, s_update
import Redstone: Absolute, Group, Simulation, init!, run!, set, at, port, state, series, reads,
    get_output, get_input, get_face

struct Plant <: AbstractComponent; ω::Float64; ζ::Float64; end
x_init(::Plant) = (q = 0.0, v = 0.0)
u_types(::Plant) = Float64
y_types(::Plant) = (y = Float64, power = Float64)
y_state(::Plant, (; x)) = (y = x.q,)
y_direct(::Plant, (; x, u)) = (power = u * x.v,)
x_deriv(p::Plant, (; x, u)) = (q = x.v, v = -p.ω^2 * x.q - 2p.ζ * p.ω * x.v + u)
struct PI <: AbstractComponent; k_p::Float64; k_i::Float64; end
s_init(::PI) = 0.0
u_types(::PI) = (ref = Float64, meas = Float64)
y_types(::PI) = Float64
y_direct(c::PI, (; s, u)) = c.k_p * (u.ref - u.meas) + s
s_update(c::PI, (; s, u, Δt)) = s + c.k_i * Δt * (u.ref - u.meas)

loop() = Group((plant = Plant(2.0, 0.3), ctl = PI(3.0, 2.0));
    local_wires = ("ctl/y" => "plant/u", "plant/y" => "ctl/meas"),
    input_wires = "ref" => "ctl/ref", output_wires = "plant/y" => "y",
    sample_times = (ctl = Absolute(1//50),))
outer() = Group((; inner = loop()); input_wires = "ref" => "inner/ref", output_wires = "inner/y" => "out")

sim = Simulation(outer(); Δt_frame = 1//1000)
init!(sim, set(u = (ref = 1.0,)))
run!(sim; t_end = 1.0)

try_read(name, f) = try
    println(rpad(name, 52), " -> ", f())
catch e
    msg = replace(sprint(showerror, e), '\n' => ' ')
    println(rpad(name, 52), " REFUSED: ", msg[1:min(end, 150)])
end
last_of(rs) = last(first(series(sim, rs).columns))

try_read("port(sim, \"inner/plant\", :y)", () -> port(sim, "inner/plant", :y))
try_read("port(sim, \"inner\", :y)", () -> port(sim, "inner", :y))
try_read("port(sim, \"\", :out)", () -> port(sim, "", :out))
try_read("port(sim, \"\", :ref)", () -> port(sim, "", :ref))
try_read("get_output(\"inner/plant\", :y)", () -> last_of(reads(a = get_output("inner/plant", :y))))
try_read("get_output(\"inner\", :y)", () -> last_of(reads(a = get_output("inner", :y))))
try_read("get_output(\"\", :out)", () -> last_of(reads(a = get_output("", :out))))
try_read("get_face(:out)", () -> last_of(reads(a = get_face(:out))))
try_read("at(\"inner\", get_face(:y))", () -> last_of(at("inner", reads(a = get_face(:y)))))
try_read("get_input(:ref)", () -> last_of(reads(a = get_input(:ref))))
try_read("at(\"inner\", get_input(:ref))", () -> last_of(at("inner", reads(a = get_input(:ref)))))
try_read("at(\"inner/ctl\", get_input(:ref))", () -> last_of(at("inner/ctl", reads(a = get_input(:ref)))))
try_read("at(\"inner/ctl\", get_input(:meas))  [wired]", () -> last_of(at("inner/ctl", reads(a = get_input(:meas)))))
try_read("at(\"inner/plant\", get_face(:power)) [not exported]", () -> last_of(at("inner/plant", reads(a = get_face(:power)))))
println("---- input faces through get_face")
full(name, f) = try
    println(name, " -> ", f())
catch e
    println(name, " REFUSED:\n", sprint(showerror, e))
end
full("get_face(:ref)", () -> last_of(reads(a = get_face(:ref))))
full("at(\"inner/ctl\", get_face(:ref))", () -> last_of(at("inner/ctl", reads(a = get_face(:ref)))))
