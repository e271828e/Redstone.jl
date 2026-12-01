# Keys that are not names, and one call that mixes a claimed face with a refused one.
module Keys
include("probe_common.jl")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
for key in (1, :gain, "gain", nothing, 1.5, :count => 1)
    err = refusal(() -> stage!(sim, key => 1.0))
    line = err isa Redstone.DiagnosticError ? message(only(diagnostics(err))) : summary(err)
    println(rpad(repr(key), 14), line[1:min(end, 110)])
end
println(rpad("not a Pair", 14), summary(refusal(() -> stage!(sim, "gain", 3.0))))

println("## a claimed face beside refused ones, then alone")
sim = Simulation(Sink(); Δt_frame = 1//10)
attach!(sim, Idle("f"), Faces(["flag"]))
init!(sim, base())
println("mixed: ", summary(refusal(() -> stage!(sim, "flag" => true, "gian" => 1.0, "count" => 2.5, "gain" => 3.0))),
        "; ring ", length(harness_ring(sim)), "; pending ", pending(sim))
stage!(sim, "flag" => true, "gain" => 3.0)
step!(sim)
println("claimed alone: ring kinds ", [nameof(typeof(d)) for d in harness_record(sim).recent],
        "; gain reads ", gather(latest(sim), get_input_face(:gain)))
end
