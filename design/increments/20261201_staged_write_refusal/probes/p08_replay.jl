# Staging under the `:replay` input mode. A valid batch is discarded at the frame
# top as `ReplayDiscardedStaging`; a batch with a bad entry is refused at the call,
# before the mode is consulted, and the replay's account carries nothing of it.
module Replaying
include("probe_common.jl")
sim = Simulation(Sink(); Δt_frame = 1//10)
init!(sim, base())
stage!(sim, "gain" => 2.0)
run!(sim; t_end = 0.5)
trc = trace(sim)

replica = Simulation(Sink(); Δt_frame = 1//10)
replay!(replica, trc; to_boundary = 1)
println("mode after replay! to boundary 1: ", mode(replica))
println("bad entry under :replay: ", summary(refusal(() -> stage!(replica, "gain" => 9.0, "gian" => 1.0, "count" => 2.5))))
println("   harness cell ring length: ", length(harness_ring(replica)), "; pending: ", pending(replica))
stage!(replica, "gain" => 9.0)
run!(replica; t_end = 0.3)
kinds = [nameof(typeof(d)) for s in Redstone.logged(replica) for w in s.status.writers if w.who == "harness" for d in w.recent]
println("valid entry under :replay, recorded over the replayed frames: ", kinds)
println("gain after the replayed frames: ", gather(latest(replica), get_input_face(:gain)), " (the recording's 2.0)")
end
