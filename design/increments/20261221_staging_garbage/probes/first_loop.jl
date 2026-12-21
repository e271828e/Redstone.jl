# first_loop.jl: the compile of a device's `loop` and of the primitives it calls,
# for a first handle type and for a second that differs in one parameter, as a
# writer's type in the handle would make every claim shape. Fresh process:
#   julia --project=test --startup-file=no ../probes/first_loop.jl
include(joinpath(pwd(), "test", "repl.jl"))
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)
mutable struct Hil <: AbstractDevice
    stages::Int
end
function loop(dev::Hil, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        snapshot === nothing && continue
        t = Float64(snapshot.t)
        stage!(handle, "a" => t, "b" => 2t, "c" => SVector(t, t, t), "d" => -t); dev.stages += 1
    end
    nothing
end
struct Other <: AbstractBinding
    faces::Vector{String}
end
is_input(::Other) = true
claims(b::Other) = b.faces
sim = Simulation(Group((; sink = Sink()); input_wires = ("a" => "sink/a", "b" => "sink/b", "c" => "sink/c", "d" => "sink/d")); Δt_frame = 1//1000)
h1 = attach!(sim, Hil(0), Enumerated("a", "b", "c", "d"))
t1 = @elapsed precompile(loop, (Hil, typeof(h1)))
detach!(sim, sim.data_plane.roster[1].dev)
h2 = attach!(sim, Hil(0), Other(["a", "b", "c", "d"]))
t2 = @elapsed precompile(loop, (Hil, typeof(h2)))
println("loop of a staging device with its primitives: first handle type ", round(1e3t1; digits = 1),
        " ms, a second handle type ", round(1e3t2; digits = 1), " ms")
