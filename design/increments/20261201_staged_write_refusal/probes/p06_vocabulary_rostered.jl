# The `:unknown_root_input` refusal's vocabulary with devices rostered: claims on
# the first and last faces, then a greedy claimant that empties the harness surface.
module Vocabulary
include("probe_common.jl")

function show_refusal(label, sim)
    err = refusal(() -> stage!(sim, "gian" => 1.0))
    d = only(diagnostics(err))
    println(label, ": surface ", sim.plane.harness.faces, ", vocabulary ", d.vocabulary)
    println("   ", message(d))
end

sim = Simulation(Sink(); Δt_frame = 1//10)
show_refusal("no device", sim)
attach!(sim, Idle("m"), Faces(["mode"]))
attach!(sim, Idle("g"), Faces(["gain"]))
show_refusal("mode and gain claimed", sim)
attach!(sim, Idle("e"), Everything())
show_refusal("greedy rostered last", sim)
init!(sim, base())
show_refusal("after init!", sim)
# The payload is a copy, never the structure's own vector.
d = only(diagnostics(refusal(() -> stage!(sim, "gian" => 1.0))))
push!(d.vocabulary, :x)
println("structure's root inputs after mutating a payload: ", sim.model.deployment.build.structure.root_inputs)
end
