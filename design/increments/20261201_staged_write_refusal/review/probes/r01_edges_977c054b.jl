# Cold review probe r01, adapted to 977c054b's `layout` keyword: edges of the harness refusal. Run from a scratch copy's root:
#   julia --project=test --startup-file=no -L test/repl.jl <this file>
using Test
include(joinpath(pwd(), "test", "utils.jl"))

module R01b
using Redstone, Test
import Redstone: AbstractComponent, AbstractDevice, AbstractBinding, x_init, u_types, y_types, y_direct,
    Simulation, init!, step!, run!, stage!, latest, set, attach!, detach!, is_input, is_greedy, claims,
    loop, diagnostics, message, DiagnosticError, Diagnostic

module A
@enum Mode OFF ON
end
module B
@enum Mode OFF ON
end

struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (gain = Float64, count = Int, mode = A.Mode)
y_types(::Sink) = (out = Float64,)
y_direct(::Sink, (; u)) = (out = u.gain,)
base() = set(u = (gain = 0.0, count = 0, mode = A.OFF))

struct Faces <: AbstractBinding; faces::Vector{String}; end
is_input(::Faces) = true
claims(b::Faces) = b.faces
mutable struct Idle <: AbstractDevice; name::String; end
loop(::Idle, handle) = nothing

ring(sim) = (@atomic sim.plane.harness_diag.batch).ring
pending(sim) = @atomic sim.plane.harness.cell.pending
caught(f) = try f(); nothing catch err; err end
show_err(err) = err === nothing ? "returned" :
    err isa DiagnosticError ? "threw " * join((message(d) for d in diagnostics(err)), " | ") :
    "threw $(typeof(err)): $(sprint(showerror, err))"

println("## 1. a harness write to a CLAIMED face whose value does not convert")
sim = Simulation(Sink(); Δt_frame = 1//10)
attach!(sim, Idle("d"), Faces(["count"]))
init!(sim, base())
err = caught(() -> stage!(sim, "count" => "high"))
println("count claimed, value \"high\": ", show_err(err))
println("  ring: ", [(nameof(typeof(d)), d.face, d.value) for d in ring(sim)])
err = caught(() -> stage!(sim, "count" => 2.5, "gain" => 1.0))
println("count claimed, value 2.5 beside gain => 1.0: ", show_err(err), "; pending ", pending(sim) !== nothing)
sim2 = Simulation(Sink(); Δt_frame = 1//10); init!(sim2, base())
println("same line, headless: ", show_err(caught(() -> stage!(sim2, "count" => "high"))))

println("\n## 2. the race arm reached deterministically: a writer compiled before a detach!")
sim = Simulation(Sink(); Δt_frame = 1//10)
attach!(sim, Idle("d"), Faces(["gain"]))
init!(sim, base())
stale = sim.plane.harness                      # surface without `gain`
detach!(sim, only(sim.plane.roster).dev)       # `gain` released: off `stale` and off the index
root_inputs = sim.model.deployment.build.structure.root_inputs
err = caught(() -> Redstone._normalize(stale, ("gain" => 1.0,), sim.plane.claimedby, sim.plane.harness_diag;
                                       layout = sim.model.exec.act.layout))
println("stale writer, released face: ", show_err(err))
println("  ring: ", [(nameof(typeof(d)), d.face, d.incumbent) for d in ring(sim)])

println("\n## 3. two types named `Mode` across modules")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
err = caught(() -> stage!(sim, "mode" => B.ON))
println(show_err(err))
println("payload related: ", repr(only(diagnostics(err)).related), "  value type: ", typeof(only(diagnostics(err)).value))

println("\n## 4. before init!, empty call, nothing value, duplicate face, Symbol key with NUL")
sim = Simulation(Sink(); Δt_frame = 1//10)
println("before init!, bad face: ", show_err(caught(() -> stage!(sim, "gian" => 1.0))))
println("before init!, good face: ", show_err(caught(() -> stage!(sim, "gain" => 1.0))), "; pending ", pending(sim) !== nothing)
init!(sim, base())
println("empty call: ", show_err(caught(() -> stage!(sim))))
println("nothing value: ", show_err(caught(() -> stage!(sim, "gain" => nothing))))
println("duplicate face, second bad: ", show_err(caught(() -> stage!(sim, "count" => 1, "count" => 1.5))),
        "; pending ", pending(sim) !== nothing)
println("key with NUL: ", show_err(caught(() -> stage!(sim, "ga\0in" => 1.0))))

println("\n## 5. the findings list's cost")
v = Diagnostic[]
println("@allocated Diagnostic[]: ", @allocated(Diagnostic[]))
sim = Simulation(Sink(); Δt_frame = 1//10)
h = attach!(sim, Idle("d"), Faces(["gain"]))
init!(sim, base())
w = h.writer
f() = Redstone._normalize(w, ("gain" => 1.0,), h.claimedby, h.diag_cell; device = h.who)
f(); f()
println("device _normalize, one entry: ", @allocated(f()), " B")
g() = Redstone._normalize(sim.plane.harness, ("count" => 1,), sim.plane.claimedby, sim.plane.harness_diag;
                          layout = sim.model.exec.act.layout)
g(); g()
println("harness _normalize, one entry: ", @allocated(g()), " B")
end
