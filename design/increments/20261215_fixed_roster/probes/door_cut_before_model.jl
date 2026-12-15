# Each door cut after `_open_run!` returns and before the model's first write.
# Run with `--project=<tree>/test` and the tree's absolute path as the argument.
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
@eval RedstoneTests begin
    const CUT = Ref(false)
    function probe()
        c = set(u = (ref = 1.0, rate = 0.5))
        for door in (:init!, :restore!, :overlay!)
            s = built_twin(); init!(s, c); step!(s; frames = 2); cp = checkpoint(s); step!(s; frames = 3)
            stop!(s); step!(s)
            CUT[] = true
            try
                door === :init! ? init!(s, c) : door === :restore! ? restore!(s, cp) : overlay!(s)
            catch e; print(door, " threw ", nameof(typeof(e))); end
            CUT[] = false
            println(": ", lifecycle(s), " frame=", s.run.frame, " clock=", s.model.exec.clock.t, " header=", s.run.trace.header === nothing ? "none" : s.run.trace.header.frame)
            try
                step!(s); t = trace(s)
                print("   step ran, latest frame=", latest(s).frame, " t=", latest(s).t)
                w = built_twin(); replay!(w, t); println("; its trace replays equal: ", snap_cells(latest(w)) == snap_cells(latest(s)))
            catch e; println("   then: ", first(sprint(showerror, e), 160)); end
        end
    end
end
@eval RedstoneTests.Redstone function LoopHooks(sim::S, roster::Vector{RosterEntry}, pacer::Nothing, mask::Vector{Bool}) where {S<:Simulation}
    $(RedstoneTests.CUT)[] && throw(InterruptException())
    LoopHooks{S}(sim, roster, pacer, mask)
end
Base.invokelatest(RedstoneTests.probe)
