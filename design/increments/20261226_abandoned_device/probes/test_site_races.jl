# The two sites whose required `Pad` can leave ahead of the frame the test asserts on.
include(joinpath(ARGS[1], "test", "RedstoneTests.jl"))
Core.eval(RedstoneTests, quote
    function greedy_site(required)
        sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
        attach!(sim, Pad("d1"), Enumerated("a"); required = false)
        gui = attach!(sim, Pad("gui"), Greedy(); required)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        stage!(gui, "b" => 5.0)
        run!(sim; t_end = 0.1)
        signal(sim, "", :b) === 5.0
    end
    function staged_site(required)
        sim = Simulation(panel_model(); Δt_frame = 1//10, Δt_base = 1//10)
        pad = attach!(sim, Pad("a"), Enumerated("in"); required)
        attach!(sim, Pad("b"), Greedy(); required = false)
        init!(sim, set(u = (in = 1.0, gain_in = 2.0)))
        stage!(pad, "in" => 3.0)
        run!(sim; t_end = 0.1)
        signal(latest(sim), "", :in) === 3.0
    end
    function rates()
        for site in (greedy_site, staged_site), required in (true, false)
            missed = count(_ -> !site(required), 1:5000)
            println(site, " required=", required, ": ", missed, " of 5000 runs miss the frame")
        end
    end
end)
invokelatest(RedstoneTests.rates)
