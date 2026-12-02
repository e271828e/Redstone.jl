# Delta check probe r05: the harness path's cost through `stage!`, 850274ae against 977c054b.
# Run from each copy's root: julia --project=test --startup-file=no -L test/repl.jl <this file>
using Test
include(joinpath(pwd(), "test", "utils.jl"))
module R05
using Redstone
import Redstone: AbstractComponent, AbstractDevice, AbstractBinding, x_init, u_types, y_types, y_direct,
    Simulation, init!, set, attach!, is_input, claims, loop, stage!
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (gain = Float64, count = Int)
y_types(::Sink) = (out = Float64,)
y_direct(::Sink, (; u)) = (out = u.gain,)
struct Faces <: AbstractBinding; faces::Vector{String}; end
is_input(::Faces) = true
claims(b::Faces) = b.faces
mutable struct Idle <: AbstractDevice; name::String; end
loop(::Idle, handle) = nothing
const SIM = Simulation(Sink(); Δt_frame = 1//10)
attach!(SIM, Idle("d"), Faces(["gain"]))
init!(SIM, set(u = (gain = 0.0, count = 0)))
on_surface(sim) = (stage!(sim, "count" => 1); sim.plane.harness.cell)
claimed(sim) = (stage!(sim, "gain" => 1.0, "count" => 1); sim.plane.harness.cell)
function bytes(f, sim)
    f(sim); f(sim)
    minimum(@allocated(f(sim)) for _ in 1:5)
end
function ns(f, sim, n)
    f(sim)
    best = Inf
    for _ in 1:7
        t = time_ns()
        for _ in 1:n
            f(sim)
        end
        best = min(best, (time_ns() - t) / n)
    end
    best
end
println("tree: ", basename(dirname(pwd() * "/")),
        "  stage! one on-surface entry: ", bytes(on_surface, SIM), " B, ", round(ns(on_surface, SIM, 100_000), digits = 1), " ns",
        "  |  stage! claimed + on-surface: ", bytes(claimed, SIM), " B, ", round(ns(claimed, SIM, 100_000), digits = 1), " ns")
end
