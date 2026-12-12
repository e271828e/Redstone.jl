# Does a device's take-then-gather allocate because `Published.latest` is
# typed `Union{Nothing,Snapshot}`? Baseline tree.
using Redstone
const R = Redstone
import Redstone: loop, is_output, reads, map_output, Simulation, attach!, init!, step!, latest, gather, get_output, set

mutable struct ProbePad <: R.AbstractDevice end
loop(::ProbePad, handle) = nothing
struct ProbeReadout{N<:NamedTuple} <: R.AbstractBinding
    r::N
end
is_output(::ProbeReadout) = true
reads(b::ProbeReadout) = b.r
map_output(nt, ::ProbeReadout) = nt

const sim = Simulation(R.workload_loop(); Δt_frame = 1//1000)
const handle = attach!(sim, ProbePad(), ProbeReadout((y = get_output("plant"), u = get_output("actuator"))))
init!(sim, set(u = (disturbance = 0.0,)))
step!(sim)

# what a device's loop does each pass
pass_untyped(handle) = (s = latest(handle); out = gather(handle, s); out.y + out.u)
# the same with the snapshot's concrete type known to the caller
pass_typed(handle, ::Type{P}) where {P} = (s = latest(handle)::P; out = gather(handle, s); out.y + out.u)

const P = typeof(latest(sim))
println("typeof(latest(sim)) concrete: ", isconcretetype(P))
println("return type of latest(handle): ", only(Base.return_types(latest, (typeof(handle),))))
println("return type of pass_untyped:   ", only(Base.return_types(pass_untyped, (typeof(handle),))))
println("return type of pass_typed:     ", only(Base.return_types(pass_typed, (typeof(handle), Type{P}))))

function loop_untyped(handle, n)
    acc = 0.0
    for _ in 1:n
        acc += pass_untyped(handle)::Float64
    end
    acc
end
function loop_typed(handle, ::Type{P}, n) where {P}
    acc = 0.0
    for _ in 1:n
        acc += pass_typed(handle, P)
    end
    acc
end
loop_untyped(handle, 10); loop_typed(handle, P, 10)
const N = 100_000
println("bytes per pass, untyped holder: ", @allocated(loop_untyped(handle, N)) / N)
println("bytes per pass, typed holder:   ", @allocated(loop_typed(handle, P, N)) / N)
t_u = minimum(@elapsed(loop_untyped(handle, N)) for _ in 1:20) / N
t_t = minimum(@elapsed(loop_typed(handle, P, N)) for _ in 1:20) / N
println("ns per pass, untyped: ", round(t_u * 1e9, digits = 1), "  typed: ", round(t_t * 1e9, digits = 1))
