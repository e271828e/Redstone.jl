# smoke.jl: run from the worktree's root.
#   julia --project=test --startup-file=no ../probes/smoke.jl
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)
root() = Group((; sink = Sink()); input_wires = ("a" => "sink/a", "b" => "sink/b", "c" => "sink/c", "d" => "sink/d"))
cond() = set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0))
sim = Simulation(root(); Δt_frame = 1 // 1000)
handle = attach!(sim, Pad("p"), Enumerated("a", "b", "c", "d"))
init!(sim, cond())
t = 0.5
stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t)
println("pending a, c: ", pending(handle, 1), " ", pending(handle, 3))
step!(sim)
println("applied: ", signal(sim, "", :a), " ", signal(sim, "", :c), " ", signal(sim, "", :d))
stage!(handle, "a" => 1)              # converts
stage!(handle, :b => 7.0)             # a Symbol key
println("batch: ", staged_batch(handle.writer))
step!(sim)
println("applied: ", signal(sim, "", :a), " ", signal(sim, "", :b))
four = ("a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t)
stage!(handle, four...); step!(sim)
println("stage! of four, clean: ", allocated_bytes(stage!, handle, four...), " B")
println("again, merging: ", allocated_bytes(stage!, handle, four...), " B")
step!(sim)
println("drain!: ", allocated_bytes(drain!, sim, sim.data_plane.roster), " B")
stage!(handle, four...)
println("drain! of four: ", allocated_bytes(drain!, sim, sim.data_plane.roster), " B")
stage!(handle, "a" => 1)
println("stage! of an Int to a Float64 face: ", allocated_bytes(stage!, handle, "a" => 1), " B")
stage!(sim, "b" => 1.0)
println("harness stage!: ", allocated_bytes(stage!, sim, "b" => 1.0), " B")
stage!(handle, "zz" => 1.0)
println("finding: ", (@atomic handle.diag_cell.batch).ring)
stage!(sim, "a" => 1.0)
println("harness: ", (@atomic sim.data_plane.harness_diag.batch).ring)
