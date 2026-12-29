# Hold the harness writer's cell through every step of a replay, and compare where the discard is reported.
using Test
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
R = RedstoneTests
R.test_function("trace")
@eval R function held_probe(hold)
    sim = Simulation(replay_model(); h_max = 1//10, Δt_base = 1//10)
    init!(sim, set(u = (ref = 1.0, rate = 0.0))); stage!(sim, "ref" => 2.0); step!(sim; steps = 400)
    trc = trace(sim); sim2 = built_twin()
    logs, _ = Test.collect_test_logs() do
        replay!(sim2, trc)
        stage!(sim2, "ref" => 99.0)
        writer = Redstone._harness_writer(sim2.data_plane)
        hold && (@atomic writer.word = Redstone.CELL_BUSY)      # a stage suspended half way
        runner = Threads.@spawn run!(sim2)
        if hold
            timedwait(() -> (n = latest(sim2); n !== nothing && n.boundary ≥ 400), 20.0; pollint = 0.01)
            @atomic writer.word = Redstone.CELL_PENDING         # it completes, for the halt to take
        end
        wait(runner)
    end
    println("hold ", hold, ": steps' total ", writer_status(latest(sim2), "harness").totals.replay_discarded,
            ", reported in all ", length(discard_reports(sim2, logs, "harness")), ", same trajectory ", same_trajectory(logged_cells(sim2), logged_cells(sim)))
end
Base.invokelatest() do; R.held_probe(false); R.held_probe(true); end
