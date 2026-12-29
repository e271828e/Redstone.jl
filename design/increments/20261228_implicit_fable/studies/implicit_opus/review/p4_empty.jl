# P4: no continuous state, stateless components, a component that cannot run at a Dual, errors of each kind inside a pass.
using Test
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_opus/test/repl.jl"); include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_opus/test/utils.jl")
import Redstone: Rodas5P, ServiceDual, StepError, DP5
struct Rigid <: AbstractComponent end          # stateless continuous, Float64 alone inside
x_init(::Rigid) = nothing; u_types(::Rigid) = Float64; y_types(::Rigid) = Float64
only64(v::Float64) = 2v
y_feedthrough(::Rigid, (; u)) = only64(u)
for (n, r) in ("discrete alone" => Group((; k = TickCounter()); sample_times = (; k = Absolute(1//4))),)
    s = Simulation(r; h_max = 1, algorithm = Rodas5P()); init!(s); run!(s; t_end = 2.0); println(n, ": t ", s.model.executor.clock.t, " nx ", length(s.model.executor.xbuf), " steps ", length(series(s, reads()).t))
    println("   dual model: ", failure(() -> (m = Model(r, ServiceDual; h_max = 1, algorithm = Rodas5P()); init!(m); step!(m))))
end
for alg in (DP5(), Rodas5P())
    e = failure(() -> Simulation(fed(Rigid()); h_max = 1, algorithm = alg)); println(nameof(typeof(alg)), " on a stateless Float64-only component: ", e === nothing ? "built" : first(split(sprint(showerror, e), '\n'), 4))
end
# errors inside the pass
struct Bad{F} <: AbstractComponent; f::F; end
x_init(::Bad) = (a = 1.0, b = 0.0); y_types(::Bad) = (a = Float64,); y_state(::Bad, (; x)) = (a = x.a,); x_deriv(c::Bad, bundle) = c.f(bundle)
late(b) = b.t isa ForwardDiff.Dual && b.t > 0.25
bads = ("field" => b -> (late(b) && b.nope; (a = -b.x.a, b = 0.0)), "keys" => b -> late(b) ? (a = -b.x.a,) : (a = -b.x.a, b = 0.0), "type" => b -> late(b) ? (a = 1f0, b = 0.0) : (a = -b.x.a, b = 0.0),
        "interrupt" => b -> (late(b) && throw(InterruptException()); (a = -b.x.a, b = 0.0)))
for (n, f) in bads
    s = Simulation(single(Bad(f)); h_max = 1//10, algorithm = Rodas5P()); init!(s)
    e = failure(() -> run!(s; t_end = 1.0)); println("--- ", n, ": ", first(split(sprint(showerror, e), "\nStack")[1], 700))
end
