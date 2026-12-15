# `init!` cut between the run's install and the drain thunks' compilation:
# `_compile_drains!` raises where an interrupt would. Run with
# `--project=<tree>/test` and the tree's absolute path as the argument.
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
@eval RedstoneTests begin
    const CUT = Ref(false)
    function probe()
        condition = set(u = (a = 0.0, b = 0.0))
        for change in (:none, :attach!, :detach!)
            sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
            dev = Pad("d")
            change === :detach! && attach!(sim, dev, Enumerated("a"))
            init!(sim, condition); step!(sim); stop!(sim); step!(sim)
            previous = sim.run.trace
            change === :attach! && attach!(sim, dev, Enumerated("a"))
            change === :detach! && detach!(sim, dev)
            CUT[] = true
            try init!(sim, condition) catch end
            CUT[] = false
            print(change, ": ", lifecycle(sim))
            stage!(sim, "b" => 7.0)
            try
                step!(sim)
                println(", b = ", signal(sim, "", :b), ", batches in the previous run's trace ",
                        length(previous.batches), " and in the new one's ", length(sim.run.trace.batches))
            catch err
                println(", ", first(sprint(showerror, err), 90), ", then ", lifecycle(sim))
            end
        end
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        CUT[] = true
        try init!(sim, condition) catch end
        CUT[] = false
        println("a first init!: ", lifecycle(sim))
    end
end
@eval RedstoneTests.Redstone function _compile_drains!(plane::DataPlane, table, trc, inherited_count::Int)
    $(RedstoneTests.CUT)[] && throw(InterruptException())
    invoke(_compile_drains!, Tuple{Any,Any,Any,Int}, plane, table, trc, inherited_count)
end
Base.invokelatest(RedstoneTests.probe)
