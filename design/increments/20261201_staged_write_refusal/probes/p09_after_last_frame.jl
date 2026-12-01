# A bad harness write that lands after a run's last frame top, three ways: from
# the script once the run has ended; from a device's `shutdown!`, inside the
# run's tail; and from a device's loop that stages through the harness writer
# rather than its handle. Run against both trees.
module AfterLastFrame
using Logging
include("probe_common.jl")

mutable struct TailStager <: AbstractDevice; sim::Any; end
loop(::TailStager, handle) = nothing
shutdown!(dev::TailStager) = (stage!(dev.sim, "gian" => 1.0); nothing)

mutable struct LoopStager <: AbstractDevice; sim::Any; end
function loop(dev::LoopStager, handle)
    wait_next_snapshot(handle)
    stage!(dev.sim, "gian" => 1.0)
    while running(handle); wait_next_snapshot(handle); end
end

println("## once the run has ended")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base()); run!(sim; t_end = 0.2)
println("   ", summary(refusal(() -> stage!(sim, "gian" => 1.0))), "; cell ring length ", length(harness_ring(sim)))
init!(sim, base()); run!(sim; t_end = 0.2)
println("   next run's harness totals: ", harness_record(sim).totals.out_of_claim, " out_of_claim")

println("## from a device's shutdown!, in the tail")
sim = Simulation(Sink(); Δt_frame = 1//10)
attach!(sim, TailStager(sim), Faces(String[]))
init!(sim, base())
logs = Logging.with_logger(Logging.SimpleLogger(IOBuffer(), Logging.Warn)) do
    buffer = IOBuffer()
    Logging.with_logger(Logging.SimpleLogger(buffer, Logging.Warn)) do
        run!(sim; t_end = 0.2)
    end
    String(take!(buffer))
end
println("   termination: ", nameof(typeof(termination(sim).source)), "; residue: ",
        [(r.writer, [nameof(typeof(d)) for d in r.recent]) for r in termination(sim).residue])
println("   log lines: ", [first(split(l, '\n'))[1:min(end, 140)] for l in split(logs, "┌ ") if !isempty(l)])

println("## from a device's loop, through the harness writer")
sim = Simulation(Sink(); Δt_frame = 1//10)
attach!(sim, LoopStager(sim), Faces(String[]))
init!(sim, base())
Redstone.pace!(sim, 1.0)
buffer = IOBuffer()
Logging.with_logger(Logging.SimpleLogger(buffer, Logging.Warn)) do
    run!(sim; t_end = 0.5)
end
device = only(w for w in latest(sim).status.writers if w.who != "harness" && w.who != "loop")
println("   device record: crash ", device.totals.crash, "; harness out_of_claim ", harness_record(sim).totals.out_of_claim,
        "; residue: ", [(r.writer, [nameof(typeof(d)) for d in r.recent]) for r in termination(sim).residue])
crash = [d for s in Redstone.logged(sim) for w in s.status.writers for d in w.recent if d isa Redstone.DeviceCrash]
println("   crash causes: ", [first(split(sprint(showerror, d.cause), '\n'))[1:min(end, 120)] for d in crash])
end
