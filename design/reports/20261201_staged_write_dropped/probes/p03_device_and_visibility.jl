# A write staged from a device's task, and where a harness rejection can be read after each kind of advance.
module Visibility
using Redstone, StaticArrays, Logging
import Redstone: AbstractComponent, AbstractDevice, AbstractBinding, x_init, u_types, y_types, y_direct, Simulation,
    init!, step!, run!, stage!, latest, logged, set, gather, get_input_face, attach!, is_input, claims, loop, running,
    wait_next_snapshot, stop!, termination, warnings

@enum Mode OFF ON
module Foreign; @enum Mode OFF ON; end

struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (gain = Float64, count = Int, mode = Mode)
y_types(::Sink) = (out = Float64,)
y_direct(::Sink, (; u)) = (out = u.gain,)
base() = set(u = (gain = 0.0, count = 0, mode = OFF))

struct Faces <: AbstractBinding
    faces::Vector{String}
end
is_input(::Faces) = true
claims(b::Faces) = b.faces

struct Stager <: AbstractDevice end
function loop(::Stager, handle)
    stage!(handle, "mode" => Foreign.ON, "gain" => 5.0, "count" => 1)   # `count` sits outside the claim
    seen = 0
    while running(handle) && seen < 3
        wait_next_snapshot(handle); seen += 1
    end
    stop!(handle)
    nothing
end

writer(snapshot, who) = only(w for w in snapshot.status.writers if startswith(w.who, who))
kinds(record) = [nameof(typeof(d)) for d in record.recent]
account(record) = "recent $(kinds(record)), totals type_mismatch $(record.totals.type_mismatch) out_of_claim $(record.totals.out_of_claim)"

println("## A. a device stages a foreign enum from its own task")
sim = Simulation(Sink(); Δt_frame = 1//10)
attach!(sim, Stager(), Faces(["mode", "gain"]))
init!(sim, base())
run!(sim; t_end = 1.0e6, pace = 100)
println("   lifecycle ended by ", nameof(typeof(termination(sim).source)), "; mode reads ",
        gather(latest(sim), get_input_face(:mode)), ", gain reads ", gather(latest(sim), get_input_face(:gain)),
        ", count reads ", gather(latest(sim), get_input_face(:count)))
println("   device record:  ", account(writer(latest(sim), "device")))
println("   harness record: ", account(writer(latest(sim), "harness")))
show(stdout, MIME("text/plain"), sim); println()
show(stdout, MIME("text/plain"), latest(sim).status); println()

println("## B. harness: init!, stage!(bad), run!  (the probe p04 sequence without the step!)")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
stage!(sim, "mode" => Foreign.ON)
run!(sim; t_end = 1)
println("   latest: ", account(writer(latest(sim), "harness")))
println("   snapshots whose `recent` holds it: frames ", [s.frame for s in logged(sim) if !isempty(writer(s, "harness").recent)])

println("## C. harness: step!, stage!(bad), run!  (the page's sequence)")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
step!(sim; t_plus = 1)
stage!(sim, "mode" => Foreign.ON)
run!(sim; t_end = 2)
println("   latest: ", account(writer(latest(sim), "harness")))
println("   snapshots whose `recent` holds it: frames ", [s.frame for s in logged(sim) if !isempty(writer(s, "harness").recent)])

println("## D. harness: step!, stage!(bad), step!, stage!(good), step!, run!  (a timetable script)")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
step!(sim; t_plus = 1)
stage!(sim, "mode" => Foreign.ON)
step!(sim; t_plus = 1)
println("   after the second step!: ", account(writer(latest(sim), "harness")))
stage!(sim, "gain" => 2.0)
step!(sim; t_plus = 1)
println("   after the third step!:  ", account(writer(latest(sim), "harness")))
run!(sim; t_end = 5)
println("   after run!:             ", account(writer(latest(sim), "harness")))
println("   totals.type_mismatch per logged frame: ",
        join(("$(s.frame):$(writer(s, "harness").totals.type_mismatch)" for s in logged(sim) if s.frame in (10, 11, 20, 30, 31, 50)), " "))
println("   snapshots whose `recent` holds it: frames ", [s.frame for s in logged(sim) if !isempty(writer(s, "harness").recent)])
show(stdout, MIME("text/plain"), sim); println()

println("## E. harness: the same script under log_every = 4")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base(); log_every = 4)
step!(sim; t_plus = 1); stage!(sim, "mode" => Foreign.ON); step!(sim; t_plus = 1); run!(sim; t_end = 5)
println("   after run!: ", account(writer(latest(sim), "harness")))
println("   logged frames ", [s.frame for s in logged(sim)][1:6], "…; with a nonzero total: ",
        [s.frame for s in logged(sim) if writer(s, "harness").totals.type_mismatch > 0],
        "; with `recent`: ", [s.frame for s in logged(sim) if !isempty(writer(s, "harness").recent)])

println("## F. harness: run! ends, stage!(bad), nothing advances again")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base()); run!(sim; t_end = 1)
stage!(sim, "mode" => Foreign.ON)
println("   latest: ", account(writer(latest(sim), "harness")), "; the cell holds ",
        length((@atomic sim.plane.harness_diag.batch).ring), " occurrence")
println("   then init! and run!: ")
init!(sim, base()); run!(sim; t_end = 1)
println("   latest of the new run: ", account(writer(latest(sim), "harness")))

println("## G. what the logger sees over the whole of D")
logger = Test = nothing
buffer = IOBuffer()
with_logger(SimpleLogger(buffer, Logging.Debug)) do
    sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
    step!(sim; t_plus = 1); stage!(sim, "mode" => Foreign.ON); step!(sim; t_plus = 1); run!(sim; t_end = 5)
end
println("   log output: ", repr(String(take!(buffer))))
end
