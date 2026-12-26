# A device that leaves at a replay's halt, under `should_abort`: its stop request
# outlives the run and ends the `step!` that continues it.
# julia --startup-file=no --project=test -t 4 <this file>
include(joinpath(@__DIR__, "..", "..", "..", "..", "test", "RedstoneTests.jl"))
const CT = Main.RedstoneTests
const C = CT.Redstone

# A cooperative device that never calls stop!: it leaves only when `running` reads false.
struct Watcher <: C.AbstractDevice end
C.loop(::Watcher, h) = (while C.running(h); C.wait_next_snapshot(h); end; nothing)

for abort in (false, true)
    sim = CT.Simulation(CT.two_root_inputs(); Δt_frame = 1 // 10)
    C.init!(sim, C.set(u = (a = 0.0, b = 0.0)))
    C.step!(sim; frames = 5)
    trc = C.trace(sim)
    sim2 = CT.Simulation(CT.two_root_inputs(); Δt_frame = 1 // 10)
    C.attach!(sim2, Watcher(), CT.Enumerated(); should_abort = abort)
    C.replay!(sim2, trc)
    C.run!(sim2)
    print("should_abort = $abort: after the replay ", C.lifecycle(sim2),
          ", stop word = ", repr(@atomic sim2.control.stop_issuer))
    n = C.step!(sim2; frames = 3)
    rec = C.termination(sim2)
    println("; step!(frames = 3) advanced $n, ", C.lifecycle(sim2), ", source = ",
            rec === nothing ? nothing : rec.source)
end
