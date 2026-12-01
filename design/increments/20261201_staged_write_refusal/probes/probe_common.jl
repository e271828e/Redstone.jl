# Shared preamble: one root primitive with a face per type, an idle device, a
# claim source by name. Included inside each probe's module.
using Redstone
import Redstone: AbstractComponent, AbstractDevice, AbstractBinding, x_init, u_types, y_types, y_direct,
    Simulation, init!, step!, run!, stage!, latest, set, gather, get_input_face, attach!, detach!,
    is_input, is_greedy, claims, loop, running, wait_next_snapshot, shutdown!, diagnostics, message,
    replay!, trace, termination, mode, live!

@enum Mode OFF ON
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (gain = Float64, count = Int, flag = Bool, mode = Mode)
y_types(::Sink) = (out = Float64,)
y_direct(::Sink, (; u)) = (out = u.gain,)
base() = set(u = (gain = 0.0, count = 0, flag = false, mode = OFF))

struct Faces <: AbstractBinding; faces::Vector{String}; end
is_input(::Faces) = true
claims(b::Faces) = b.faces
struct Everything <: AbstractBinding end
is_input(::Everything) = true
is_greedy(::Everything) = true
mutable struct Idle <: AbstractDevice; name::String; end
Idle() = Idle("idle")
loop(::Idle, handle) = nothing

harness_record(sim) = only(w for w in latest(sim).status.writers if w.who == "harness")
harness_ring(sim) = (@atomic sim.plane.harness_diag.batch).ring
pending(sim) = @atomic sim.plane.harness.cell.pending
refusal(f) = try f(); nothing catch err; err end
summary(err) = err === nothing ? "returned" :
    err isa Redstone.DiagnosticError ?
        "threw $(typeof(err)): " * join(("$(d.reason) $(repr(d.argument))" for d in diagnostics(err)), "; ") :
        "threw $(typeof(err))"
