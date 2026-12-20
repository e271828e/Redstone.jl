# A trace page refused mid-run, on probes/wt_refuse: `_record!` throws the
# `SystemError` of a refused mapping where it would map the second page.
# Writer 1 is a device on `a` (28 B a record), writer 2 the harness on b, c, d
# (52 B). Frame 1 stages the device alone, frames 2..13107 both, so frame 13108
# finds 68 B free: the device's record fits, the harness's does not.
# Run: julia --project=test probes/page_refused.jl from probes/wt_refuse.
include(joinpath(pwd(), "test", "repl.jl"))
four() = Group((; s = Sum(sa = 1.0, sb = 1.0), t = Sum(sa = 1.0, sb = 1.0));
               input_wires = ("a" => "s/a", "b" => "s/b", "c" => "t/a", "d" => "t/b"))
sim = Simulation(four(); Δt_frame = 1//10)
handle = attach!(sim, Pad("d"), Enumerated("a"))
init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0)))
stage!(handle, "a" => 1.0); step!(sim)
err = nothing
for k in 2:13_200
    stage!(handle, "a" => Float64(k))
    stage!(sim, "b" => -k, "c" => k / 3, "d" => k + 0.25)
    global err = try step!(sim); nothing catch e; e end
    err === nothing || break
end
println("step! threw: ", typeof(err))
err isa StepError && println("cursor: ", err.cursor, ", host ", err.host, ", boundary ", err.boundary,
                             ", cause ", typeof(err.cause))
println("message: ", first(sprint(showerror, err), 600))
println("lifecycle: ", lifecycle(sim), ", run frame ", sim.run.frame, ", termination ", termination(sim))
trc = trace(sim)
println("trace(sim): ", length(trc.batches), " records, frames ", trc.frames,
        ", last two ", trc.batches[end - 1:end])
println("pages ", length(sim.run.trace.pages), ", used ", sim.run.trace.used, " of ", sim.run.trace.page_bytes)
cell(f) = gather_cell(sim.model.exec.table, sim.model.exec.act.layout.addr[("", f)])
println("table: a = ", cell(:a), ", b = ", cell(:b), ", c = ", cell(:c))
# the decoded trace replays on a twin up to the last frame it holds whole
twin = Simulation(four(); Δt_frame = 1//10)
init!(twin, set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0)))
replay!(twin, trc)
println("replay of the partial trace: lifecycle ", lifecycle(twin), ", frame ", twin.run.frame,
        ", a = ", signal(twin, "", :a), ", b = ", signal(twin, "", :b))
for door in (() -> init!(sim, set(u = (a = 0.0, b = 0.0, c = 0.0, d = 0.0))),)
    try door(); println("init! after: ", lifecycle(sim)) catch e; println("init! after threw ", typeof(e), ": ", first(sprint(showerror, e), 300)) end
end
