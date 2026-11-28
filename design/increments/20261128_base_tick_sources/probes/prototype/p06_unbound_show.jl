# Part B draft: a deployment with no base tick, and the three cases.
using Redstone
import Redstone: AbstractComponent, Group, Relative, Absolute, Deployment, build, descriptor, diagnostics, DiagnosticError
import Redstone: s_init, y_types, y_state, s_update, u_types, y_direct, x_init
struct G <: AbstractComponent end
u_types(::G) = (e = Float64,)
x_init(::G) = nothing
y_types(::G) = (out = Float64,)
y_direct(::G, (; u)) = (out = u.e,)
struct Tick <: AbstractComponent end
s_init(::Tick) = (n = 0,)
y_types(::Tick) = (n = Int,)
y_state(::Tick, (; s)) = (n = s.n,)
s_update(::Tick, (; s)) = (n = s.n + 1,)
unticked = Group((; s = Group((; g = G()); input_wires = ("in" => "g/e",)));
                 input_wires = ("in" => "s/in",), sample_times = (; s = Relative(2, 1)))
d = Deployment(build(unticked); Δt_frame = 1//100)
println(repr(d)); show(stdout, MIME("text/plain"), d); println()
g = Deployment(build(unticked); Δt_frame = 1//100, Δt_base = 1//300)
show(stdout, MIME("text/plain"), g); println()
try
    Deployment(build(Group((; a = Tick()); sample_times = (; a = Relative(3)))); Δt_frame = 1//10)
catch err
    println(sprint(showerror, err))
end
mixed = Group((; a = Tick(), b = Tick()); sample_times = (; a = Absolute(1//500), b = Relative(5)))
try
    Deployment(build(mixed); Δt_frame = 1//10)
catch err
    println(sprint(showerror, err))
end
