# On the patched worktree: what the refusal pass adds to a harness `stage!`, where a refusal lands when the call
# runs on a spawned task, a claimed face beside a refused one, and a valid write staged before a door.
module Cost
using Redstone
import Redstone: AbstractComponent, AbstractDevice, AbstractBinding, x_init, u_types, y_types, y_direct, Simulation,
    init!, step!, run!, stage!, latest, set, gather, get_input_face, attach!, is_input, claims, loop

struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (gain = Float64, count = Int, flag = Bool)
y_types(::Sink) = (out = Float64,)
y_direct(::Sink, (; u)) = (out = u.gain,)
base() = set(u = (gain = 0.0, count = 0, flag = false))
struct Faces <: AbstractBinding; faces::Vector{String}; end
is_input(::Faces) = true
claims(b::Faces) = b.faces
struct Idle <: AbstractDevice end
loop(::Idle, handle) = nothing

sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
function staged_old(sim, n)      # the path before the patch: normalize and merge
    plane = sim.plane
    for k in 1:n
        batch = Redstone._normalize(plane.harness, ("gain" => Float64(k), "count" => k), plane.claimedby, plane.harness_diag)
        Redstone.stage_batch!(plane.harness, batch)
    end
end
staged_new(sim, n) = for k in 1:n; stage!(sim, "gain" => Float64(k), "count" => k); end
staged_old(sim, 10); staged_new(sim, 10)
n = 200_000
old = minimum(@elapsed(staged_old(sim, n)) for _ in 1:5) / n
new = minimum(@elapsed(staged_new(sim, n)) for _ in 1:5) / n
println("harness stage! of two entries: ", round(old * 1e9), " ns before, ", round(new * 1e9), " ns with the refusal pass")

println("## a refusal on a spawned task")
task = Threads.@spawn stage!(sim, "gian" => 1.0)
println("   the spawning code sees nothing until it waits; istaskfailed after wait: ",
        (try wait(task) catch end; istaskfailed(task)))
println("   the task's exception: ", first(split(sprint(showerror, task.exception), '\n')), " …")

println("## a claimed face beside a refused one, then alone")
sim = Simulation(Sink(); Δt_frame = 1//10)
attach!(sim, Idle(), Faces(["flag"]))
init!(sim, base())
try stage!(sim, "flag" => true, "gian" => 1.0) catch err; println("   thrown: ", length(Redstone.diagnostics(err)), " diagnostic; cell holds ", length((@atomic sim.plane.harness_diag.batch).ring)) end
stage!(sim, "flag" => true, "gain" => 2.0)
println("   claimed alone: returns, cell holds ", [nameof(typeof(d)) for d in (@atomic sim.plane.harness_diag.batch).ring])

println("## a valid write staged before a door")
sim = Simulation(Sink(); Δt_frame = 1//10)
stage!(sim, "gain" => 5.0)
init!(sim, base()); step!(sim)
println("   gain reads ", gather(latest(sim), get_input_face(:gain)), "; harness record: ", only(w for w in latest(sim).status.writers if w.who == "harness").totals)
end
