# Probe: what silence and `:derive` do today on anchored models.
using Redstone
import Redstone: AbstractComponent, x_init, s_init, u_types, y_types,
    y_state, y_direct, x_deriv, s_update
import Redstone: Absolute, Relative, Group, Deployment, build, diagnostics

struct Plant <: AbstractComponent
    ω::Float64
    ζ::Float64
end
x_init(::Plant) = (q = 0.0, v = 0.0)
u_types(::Plant) = Float64
y_types(::Plant) = (y = Float64, power = Float64)
y_state(::Plant, (; x)) = (y = x.q,)
y_direct(::Plant, (; x, u)) = (power = u * x.v,)
x_deriv(p::Plant, (; x, u)) = (q = x.v, v = -p.ω^2 * x.q - 2p.ζ * p.ω * x.v + u)

struct PI <: AbstractComponent
    k_p::Float64
    k_i::Float64
end
s_init(::PI) = 0.0
u_types(::PI) = (ref = Float64, meas = Float64)
y_types(::PI) = Float64
y_direct(c::PI, (; s, u)) = c.k_p * (u.ref - u.meas) + s
s_update(c::PI, (; s, u, Δt)) = s + c.k_i * Δt * (u.ref - u.meas)

loop() = Group((plant = Plant(2.0, 0.3), ctl = PI(3.0, 2.0));
    local_wires = ("ctl/y" => "plant/u", "plant/y" => "ctl/meas"),
    input_wires = "ref" => "ctl/ref",
    output_wires = "plant/y" => "y",
    sample_times = (ctl = Absolute(1//50),))

report(label, f) = try
    d = f()
    println(label, ": binds, Δt_base = ", d.Δt_base, ", rows = ",
            [(r.path, r.D, r.Φ, r.Δt) for r in d.schedule.rows])
catch err
    println(label, ": refused, ",
            [(d.parameter, d.reason) for d in diagnostics(err)])
end

b = build(loop())
report("README loop, frame 1//1000, silence", () -> Deployment(b; Δt_frame = 1//1000))
report("README loop, frame 1//10, silence  ", () -> Deployment(b; Δt_frame = 1//10))
report("README loop, frame 1//10, :derive  ", () -> Deployment(b; Δt_frame = 1//10, Δt_base = :derive))

# Two controllers in a scope anchored at the root, `Relative` inside it.
fcs() = Group((inner = PI(3.0, 2.0), outer = PI(1.0, 0.5));
    local_wires = ("outer/y" => "inner/ref",),
    input_wires = ("ref" => "outer/ref", "meas" => ("inner/meas", "outer/meas")),
    output_wires = "inner/y" => "y",
    sample_times = (inner = Relative(1), outer = Relative(5, 2)))
vehicle() = Group((plant = Plant(2.0, 0.3), fcs = fcs());
    local_wires = ("fcs/y" => "plant/u", "plant/y" => "fcs/meas"),
    input_wires = "ref" => "fcs/ref",
    output_wires = "plant/y" => "y",
    sample_times = (fcs = Absolute(1//200),))
try
    v = build(vehicle())
    println("nested timings: ", [(c.path, Tuple(c.timing)) for c in v.structure.components if c.timing !== nothing])
    report("nested, frame 1//100, :derive ", () -> Deployment(v; Δt_frame = 1//100, Δt_base = :derive))
    report("nested, frame 1//100, silence ", () -> Deployment(v; Δt_frame = 1//100))
catch err
    println("nested model did not build: ", sprint(showerror, err)[1:min(end, 600)])
end
