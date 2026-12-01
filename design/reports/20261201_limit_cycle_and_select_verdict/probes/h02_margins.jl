# The design study, second pass, plain loop: the added command delay each shortlisted design
# tolerates on steps of 50, 100 and 200 m, by the tracker's rate, the limiter's rate and what the
# tracker reads. Measured means sampled and held as `sensing` does, without noise.
include(joinpath(@__DIR__, "h_common.jl")); include(joinpath(@__DIR__, "h_candidates.jl"))
const steps = (50.0, 100.0, 200.0)
println("design                          | 200/200 true | 200/200 meas | 50/200 meas | 200/1600 meas | 50/1600 meas   (ms; -5 means it cycles with no added delay)")
for (label, e) in candidates
    g = gains_of(e)
    @printf("%-31s | %8.0f     | %8.0f     | %8.0f    | %8.0f      | %8.0f\n", label,
            delay_margin(g; steps, max_ms = 150.0, tracker_every = 2, limiter_every = 2),
            delay_margin(g; steps, max_ms = 150.0, tracker_every = 2, limiter_every = 2, measured = true),
            delay_margin(g; steps, max_ms = 150.0, tracker_every = 8, limiter_every = 2, measured = true),
            delay_margin(g; steps, max_ms = 150.0, grid_ms = 10.0, h = 1 / 1600, tracker_every = 8, limiter_every = 1, measured = true),
            delay_margin(g; steps, max_ms = 150.0, grid_ms = 10.0, h = 1 / 1600, tracker_every = 32, limiter_every = 1, measured = true))
end
