# Run from refuse_wt, whose `_reserved` refuses the trace page numbered
# `Redstone.REFUSE_AT[]`. Each door refused at its first page, then a page
# refused inside the loop.
include(joinpath(@__DIR__, "prelude.jl"))
four() = Group((; s = Sum(sa = 1.0, sb = 1.0), t = Sum(sa = 1.0, sb = 1.0));
               input_wires = ("a" => "s/a", "b" => "s/b", "c" => "t/a", "d" => "t/b"))
zero4() = set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0))
sim = Simulation(four(); Δt_frame = 1//10)
init!(sim, zero4())
for k in 1:3; stage!(sim, "a" => Float64(k)); step!(sim); end
old_run, before, cp = sim.run, trace(sim), checkpoint(sim)
GC.gc(); GC.gc()
mapped0 = LOG_MAPPED[]
doors = ("init!" => () -> init!(sim, zero4()), "overlay!" => () -> overlay!(sim),
         "restore!(cp)" => () -> restore!(sim, cp), "restore!(state)" => () -> restore!(sim, cp.state),
         "replay!" => () -> replay!(sim, before))
for (name, door) in doors
    Redstone.REFUSE_AT[] = Redstone.TRACE_PAGE_CALLS[] + 1
    err = try door(); nothing catch e; e end
    d = err isa DiagnosticError ? err.carried : err
    refused = d isa ArgumentInvalid && d.reason === :reservation && d.argument === :trace
    held = LOG_MAPPED[] - mapped0
    GC.gc(); GC.gc()
    println(rpad(name, 16), " refused as ruled: ", refused, " old run: ", sim.run === old_run,
            " lifecycle: ", lifecycle(sim), " trace same: ", trace(sim).batches == before.batches,
            " mapped held: ", held, " after gc: ", LOG_MAPPED[] - mapped0)
    refused || println("   got: ", err)
end
Redstone.REFUSE_AT[] = 0
# a page refused inside the loop: the second page of a fresh run
init!(sim, zero4())
Redstone.REFUSE_AT[] = Redstone.TRACE_PAGE_CALLS[] + 1
k = 0
err = try
    while true
        global k += 1
        stage!(sim, "a" => Float64(k), "b" => -Float64(k), "c" => k / 3, "d" => k / 7)
        step!(sim)
        k > 40_000 && error("no refusal")
    end
catch e
    e
end
Redstone.REFUSE_AT[] = 0
println("loop refusal: ", typeof(err), " cause ", typeof(err.cause), " lifecycle ", lifecycle(sim))
trc = trace(sim)
println("records ", length(trc.batches), " last frame ", last(trc.batches).frame, " frames ", trc.frames,
        " staged up to k = ", k)
println("table a = ", signal(sim, "", :a), " last recorded a = ", last(last(trc.batches).entries[1]))
twin = Simulation(four(); Δt_frame = 1//10)
init!(twin, zero4())
replay!(twin, trc)
println("twin inputs equal: ", all(f -> signal(twin, "", f) === signal(sim, "", f), (:a, :b, :c, :d)))
