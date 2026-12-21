# The body of "a value converts on neither writer", which stages no value wider than its face.
using Redstone
import Redstone: stage!, Simulation, Group, init!, set, Library, attach!, AbstractDevice, AbstractBinding, loop, is_input, claims
struct Dev <: AbstractDevice end
loop(::Dev, handle) = nothing
struct Bind <: AbstractBinding end
is_input(::Bind) = true
claims(::Bind) = ("a","b")
root() = Group((; g = Library.SumJunction{Float64,2}()); input_wires = ("a"=>"g/in1","b"=>"g/in2"))
sim = Simulation(root(); Δt_frame=1//10); h = attach!(sim, Dev(), Bind()); init!(sim, set(u=(a=0.0,b=0.0)))
stage!(h, "a" => 1, "b" => 7.0); stage!(h, "a" => 1.0f0)
ring = (@atomic h.diag_cell.batch).ring
b = Redstone._held_batch(h.writer.cell)
println("device: findings ", length(ring), " mask ", b.mask, " staged a ", b.staged[1], length(ring) == 2 && b.mask == (false, true) ? "  GREEN" : "  RED")
hs = Simulation(root(); Δt_frame=1//10); init!(hs, set(u=(a=0.0,b=0.0)))
thrown = try stage!(hs, "b" => 7.0, "a" => 1); false catch; true end
println("harness: refused ", thrown, thrown ? "  GREEN" : "  RED")
