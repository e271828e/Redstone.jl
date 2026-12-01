# Finding 1: the framework's run under an offset limiter, the margin of the chapter's own rates, and
# what a retuned loop does. Plain loop and framework side by side.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))
include(joinpath(@__DIR__, "plain_loop.jl"))
const plant = Longitudinal()
const gains = lqr_gains(linearization)
const trim = (x = SVector{5}(linearization.x₀), u = SVector{2}(linearization.u₀), z = SVector{2}(linearization.y₀))
verdict(swing) = swing > 1e-3 ? "CYCLES" : "settles"
line(label, f) = @printf("%-66s peak %8.3f late h %8.4f swing %.3e period %.4f  %s\n", label, f.peak, f.late_h, f.swing, f.period, verdict(f.swing))
run_plain(; h_ref = 1050.0, g = gains, kw...) = plain_figures(plain_flight(PlainLoop(; kw...), plant, g, trim), h_ref)

println("== F. the framework: tracker and limiters at 50 Hz, the limiters' phase Φ base ticks after the tracker's")
for Φ in (0, 1, 2)
    base = variant(; rate = 4, x = :true, noise_psd = quiet)
    act = base.children.actuators
    model = Group(base; children = merge(base.children, (actuators = Group(act; sample_times = (δe_limiter = Relative(4, Φ),
                                                                                              δt_limiter = Relative(4, Φ))),)))
    sim = fly(model, step_writes(); start = TRACKER)
    t, h, lim = logged_times(sim), logged_signal(sim, "plant", :h), logged_signal(sim, "actuators/δe_limiter", "")
    late = t .>= 90
    @printf("framework Φ = %d (%2d ms): peak %8.3f late h %8.4f swing %.3e  %s\n", Φ, 5Φ, maximum(h), maximum(abs, h[late] .- 1050),
            (maximum(lim[late]) - minimum(lim[late])) / 2, verdict((maximum(lim[late]) - minimum(lim[late])) / 2))
    line(@sprintf("plain, limiter %d steps late", 2Φ), run_plain(; tracker_every = 8, limiter_every = 8, limiter_phase = 2Φ))
end

println("\n== G. the plain loop: a near-continuous limiter at 3200 Hz behind each tracker rate, and an added delay")
for (label, every) in (("50 Hz", 64), ("100 Hz", 32), ("200 Hz", 16), ("400 Hz", 8))
    for d in (0, 8, 16, 24)
        line(@sprintf("tracker %s, limiter 3200 Hz, delay %.1f ms", label, 1000d / 3200),
             run_plain(; h = 1 / 3200, tracker_every = every, limiter_every = 1, command_delay = d))
    end
end
println("   the chapter's rates, 200 Hz / 200 Hz at h = 1/400, the command delayed in steps of 2.5 ms")
for d in 0:4
    line(@sprintf("200 Hz / 200 Hz, delay %.1f ms", 2.5d), run_plain(; tracker_every = 2, limiter_every = 2, command_delay = d))
end

println("\n== H. the 50 Hz tracker behind the 200 Hz limiter with a softer elevator weight, and the chapter's weights")
for δe_excursion in (0.2, 0.3, 0.4, 0.6)
    g = lqr_gains(linearization; r = map(e -> 1 / e^2, (δe = δe_excursion, δt = 0.3)))
    line(@sprintf("r from δe = %.1f rad: K_q %.3f K_θ %.3f K_h %.4f", δe_excursion, g.K_fbk[1, 4], g.K_fbk[1, 3], g.K_fbk[1, 5]), run_plain(; g))
end
for (label, every) in (("10 Hz / 10 Hz", (40, 40)), ("10 Hz / 200 Hz", (40, 2)))
    line("tracker and limiter at $label, 50 m step", run_plain(; tracker_every = every[1], limiter_every = every[2]))
end

println("\n== I. the framework, chapter 9's model as built (measured state, noise on, tracker at 200 Hz) under larger steps")
for h_step in (50.0, 100.0, 200.0)
    sim = fly(flight_modes(solution, linearization), step_writes(; h_step); start = TRACKER, t_end = 180.0)
    t, h, lim = logged_times(sim), logged_signal(sim, "plant", :h), logged_signal(sim, "actuators/δe_limiter", "")
    late = t .>= 150
    @printf("step %5.1f m: peak %8.3f late h %8.4f limiter swing %.3e\n", h_step, maximum(h), maximum(abs, h[late] .- (1000 + h_step)),
            (maximum(lim[late]) - minimum(lim[late])) / 2)
end
