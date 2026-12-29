# E. A row lost to something that is no state: a root input at zero, a discrete output at zero, the clock at zero.
# Rule: a treatment loses the row silently if the attempts pass BS3's and nothing is reported.
using Redstone, ForwardDiff, Logging
import Redstone: Simulation, Group, Absolute, init!, run!, set, state, Rodas5P, BS3, AbstractComponent, x_init, s_init, s_update, u_types, x_deriv, y_state, y_types, latest
global_logger(NullLogger())
struct P{K} <: AbstractComponent; end
Redstone.x_init(::P) = (a = 1.0, b = 0.5)
Redstone.u_types(::P) = (u = Float64,)
Redstone.y_types(::P) = (y = Float64,)
Redstone.y_state(::P, (; x)) = (y = x.a,)
Redstone.x_deriv(::P{:u}, (; x, u, t)) = (a = -1e4 * (x.a - cos(t)) + sqrt(u.u), b = -x.b)
Redstone.x_deriv(::P{:t0}, (; x, u, t)) = (a = -1e4 * (x.a - cos(t)) + sqrt(0.0 * t) + 0.0 * u.u, b = -x.b)
struct Zero <: AbstractComponent; end
Redstone.s_init(::Zero) = (k = 0.0,); Redstone.y_types(::Zero) = (y = Float64,)
Redstone.y_state(::Zero, (; s)) = (y = 0.0 * s.k,); Redstone.s_update(::Zero, (; s)) = (k = s.k + 1,)
for (name, g, cond) in (("root input at 0", Group((p = P{:u}(),); input_wires = ("u" => "p/u",)), set(u = (u = 0.0,))),
                        ("discrete output at 0", Group((d = Zero(), p = P{:u}()); local_wires = ("d/y" => "p/u",), sample_times = (d = Absolute(1//1),)), set()),
                        ("sqrt(0t)", Group((p = P{:t0}(),); input_wires = ("u" => "p/u",)), set(u = (u = 0.0,)))), tol in (1e-3, 1e-6), A in (Rodas5P, BS3)
    s = Simulation(g; h_max = 1, algorithm = A(tol, tol * 1e-3))
    r = try init!(s, cond); run!(s; t_end = 3.0); "$(latest(s).boundary) steps" catch e first(replace(sprint(showerror, e), "\n" => " "), 200) end
    snap = latest(s)
    tot = snap === nothing ? [] : [string(k) => getfield(w.totals, k) for w in snap.status.writers for k in fieldnames(typeof(w.totals)) if getfield(w.totals, k) != 0]
    println(rpad(name, 22), rpad(nameof(A), 8), tol, "  ", r, "  reports ", tot)
end
