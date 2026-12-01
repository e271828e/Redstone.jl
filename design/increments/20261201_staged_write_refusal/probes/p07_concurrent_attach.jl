# The refusal under a concurrent `attach!`/`detach!`. One task stages the root
# input `mode`, which the roster claims and releases in turn, while another task
# attaches and detaches a device claiming it. `mode` names a root input, so no
# call may be refused.
# The calls that the claim-index rule (the report's patch: a face off the surface
# and off the index is refused) would have refused land here as OutOfClaimEntry.
# Run with -t 4.
module Concurrent
include("probe_common.jl")

const N = 200_000
sim = Simulation(Sink(); Δt_frame = 1//10)
init!(sim, base())
plane = sim.plane
stop = Threads.Atomic{Bool}(false)
roster_changes = Threads.Atomic{Int}(0)
churn = Threads.@spawn begin
    dev = Idle("churn")
    while !stop[]
        attach!(sim, dev, Faces(["mode"]))
        detach!(sim, dev)
        Threads.atomic_add!(roster_changes, 2)
    end
end
refused = 0; other = Dict{String,Int}(); staged = 0
for k in 1:N
    err = refusal(() -> stage!(sim, "mode" => ON))
    if err === nothing
        global staged += 1
    elseif err isa Redstone.DiagnosticError
        global refused += 1
    else
        key = string(nameof(typeof(err)))
        other[key] = get(other, key, 0) + 1
    end
end
stop[] = true
wait(churn)
println("threads ", Threads.nthreads(), "; ", N, " stage! calls beside ", roster_changes[], " roster changes")
println("refused by the build rule: ", refused, "; returned: ", staged, "; other throws by type: ", other)
batch = @atomic sim.plane.harness_diag.batch
racing = count(d -> d isa Redstone.OutOfClaimEntry, batch.ring) + batch.suppressed.out_of_claim
claimed = count(d -> d isa Redstone.ClaimedFaceEntry, batch.ring) + batch.suppressed.claimed_face
println("recorded: ClaimedFaceEntry ", claimed, ", OutOfClaimEntry (face released by a racing detach, ",
        "each one a call the claim-index rule would have refused) ", racing)
end
