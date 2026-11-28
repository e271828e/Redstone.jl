# Probe: the utilization advisory and the row's Δt float under derivation today.
using Redstone, Logging
import Redstone: AbstractComponent, s_init, u_types, y_types, y_direct, s_update
import Redstone: Absolute, Group, Deployment, build, warnings

struct PI <: AbstractComponent
    k_p::Float64
    k_i::Float64
end
s_init(::PI) = 0.0
u_types(::PI) = (ref = Float64, meas = Float64)
y_types(::PI) = Float64
y_direct(c::PI, (; s, u)) = c.k_p * (u.ref - u.meas) + s
s_update(c::PI, (; s, u, Δt)) = s + c.k_i * Δt * (u.ref - u.meas)

pair(rates) = build(Group((a = PI(1.0, 1.0), b = PI(1.0, 1.0));
    input_wires = ("ref" => ("a/ref", "b/ref"), "meas" => ("a/meas", "b/meas")),
    output_wires = ("a/y" => "ya", "b/y" => "yb"),
    sample_times = rates))

quiet(f) = with_logger(f, NullLogger())
show_case(label, d) = println(label, ": Δt_base = ", d.Δt_base, ", rows = ",
    [(r.path, r.D, r.Φ, r.Δt) for r in d.schedule.rows], ", warnings = ",
    [nameof(typeof(w)) for w in warnings(d)])

b = pair((a = Absolute(1//50), b = Absolute(1//30)))
show_case("50 Hz and 30 Hz, derived      ", quiet(() -> Deployment(b; Δt_frame = 1//100, Δt_base = :derive)))
b = pair((a = Absolute(1//50), b = Absolute(1//50, 1//100)))
show_case("50 Hz twice, one offset by half", quiet(() -> Deployment(b; Δt_frame = 1//100, Δt_base = :derive)))
b = pair((a = Absolute(3//10), b = Absolute(3//10)))
show_case("3//10 anchors, frame default   ", quiet(() -> Deployment(b; Δt_frame = 1//10)))
show_case("3//10 anchors, derived         ", quiet(() -> Deployment(b; Δt_frame = 1//10, Δt_base = :derive)))
