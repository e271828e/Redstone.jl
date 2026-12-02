# Cold review probe r02: the device path's staging cost, base against tip. Run from each copy's root:
#   julia --project=test --startup-file=no -L test/repl.jl <this file>
using Test
include(joinpath(pwd(), "test", "utils.jl"))
module R02
using Redstone
import Redstone: AbstractComponent, AbstractDevice, AbstractBinding, x_init, u_types, y_types, y_direct,
    Simulation, init!, set, attach!, is_input, claims, loop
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
sim = Simulation(Sink(); Δt_frame = 1//10)
h = attach!(sim, Idle("d"), Faces(["gain", "count"]))
init!(sim, set(u = (gain = 0.0, count = 0)))
writes = ("gain" => 1.0, "count" => 2)
f(h, writes) = Redstone._normalize(h.writer, writes, h.claimedby, h.diag_cell; device = h.who)
function bytes(h, writes)
    f(h, writes)
    minimum(@allocated(f(h, writes)) for _ in 1:5)
end
function ns(h, writes, n)
    f(h, writes)
    best = Inf
    for _ in 1:7
        t = time_ns()
        for _ in 1:n
            f(h, writes)
        end
        best = min(best, (time_ns() - t) / n)
    end
    best
end
println("tree: ", basename(dirname(pwd() * "/")), "  device _normalize, two entries: ",
        bytes(h, writes), " B, ", round(ns(h, writes, 200_000), digits = 1), " ns (least of 7 x 200k)")
end
