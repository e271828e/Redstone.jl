# The four paths that read or write a root input, on a container face, under the prototype:
# stage!, get_input_face, a condition, and trim.
module P06
using Test
include(joinpath(@__DIR__, "..", "probe_value", "test", "repl.jl"))
include(joinpath(@__DIR__, "..", "probe_value", "test", "utils.jl"))
import Redstone: x_deriv, y_state

const Knob = @NamedTuple{z::ComplexF64, gear::Gear}
struct Driven{P} <: AbstractComponent end
x_init(::Driven) = (x = 0.0,)
u_types(::Driven{P}) where {P} = (q = P,)
y_types(::Driven) = (x = Float64,)
y_state(::Driven, (; x)) = (x = x.x,)
level(q::NamedTuple) = real(q.z) * (q.gear === down ? 2 : 1)
x_deriv(::Driven, (; x, u)) = (x = level(u.q) - x.x,)

knob_model() = fed(Driven{Knob}(), :q)
read_in(sim) = gather_reads(_compile_reads(reads(k = get_input_face(:in), re = get_input_face("in.z.re")),
                                           sim.model.deployment.build), sim.model.exec)

sim = Simulation(knob_model(); Δt_frame = 1//10)
init!(sim, set(u = (in = (z = 1.0 + 2.0im, gear = up),)))
println("after init!: ", read_in(sim))
stage!(sim, "in" => (z = 3.0 + 0.0im, gear = down))
println("staged, before the frame: ", read_in(sim))
step!(sim; t_plus = 0.1)
println("after a frame: ", read_in(sim))
r = try stage!(sim, "in" => (z = 1.0, gear = :high)) catch err; err end
println("stage! unconvertible: ", r isa DiagnosticError ? [(d.reason, d.related) for d in diagnostics(r)] : r)
r = try stage!(sim, "in" => 2.0 + 0.0im) catch err; err end
println("stage! bare complex: ", r isa DiagnosticError ? [(d.reason, d.related) for d in diagnostics(r)] : r)

# trim: decide the knob's real part so that x holds at 0.6, gear down.
decide(d) = combine(at("c", set(x = (x = 0.6,))), set(u = (in = (z = complex(d.u, 0.0), gear = down),)))
problem = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,), condition = decide,
                      reads = reads(ẋ = get_deriv("c", :x)), residuals = (r, d) -> (hold = r.ẋ,),
                      tolerances = (hold = 1e-12,))
tsim = Simulation(knob_model(); Δt_frame = 1//10)
report = trim!(tsim, problem; baseline = set(u = (in = (z = 0.0im, gear = up),)))
println("trim: converged=", report.converged, " u=", report.solution.u, " read=", read_in(tsim))

# linearize about a point, the input as a tap
lsim = Simulation(knob_model(); Δt_frame = 1//10)
init!(lsim, set(u = (in = (z = 0.5 + 0im, gear = up),)))
lin = try linearize(lsim, taps(x = (x = get_state("c", :x),), u = (re = get_input_face("in.z.re"),))) catch err; err end
println("linearize: ", lin isa Exception ? sprint(showerror, lin)[1:min(end, 400)] : (lin.A, lin.B))
end
