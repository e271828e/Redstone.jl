# Finding 1: what the plain loop says about the cause. No framework run here; the package gives the
# trim, the gains and the plant's physics.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "plain_loop.jl"))
const plant = Longitudinal()
const gains = lqr_gains(linearization)
const trim = (x = SVector{5}(linearization.x₀), u = SVector{2}(linearization.u₀), z = SVector{2}(linearization.y₀))
verdict(f) = f.swing > 1e-3 ? "CYCLES" : "settles"
line(label, f) = @printf("%-58s peak %8.3f late h %8.4f swing %.3e period %.4f  %s\n", label, f.peak, f.late_h, f.swing, f.period, verdict(f))
run_plain(; h_ref = 1050.0, kw...) = plain_figures(plain_flight(PlainLoop(; kw...), plant, gains, trim), h_ref)

println("== A. the cycle of the 50 Hz tracker and 200 Hz limiter, handed at 60 s to other rates, to 180 s")
for (label, late) in (("stays at 50 Hz / 200 Hz", (8, 2)), ("to 200 Hz / 200 Hz, the chapter's rates", (2, 2)), ("to 50 Hz / 50 Hz", (8, 8)),
                      ("to 400 Hz / 400 Hz", (1, 1)), ("to 100 Hz / 200 Hz", (4, 2)))
    line(label, run_plain(; switch_t = 60.0, late, t_end = 180.0))
end

println("\n== B. tracker and limiter both at 3200 Hz, the command delayed on its way to the limiter; 50 m step")
for d in (0, 4, 8, 10, 12, 14, 16, 20, 24, 32)
    line(@sprintf("delay %5.3f ms", 1000d / 3200), run_plain(; h = 1 / 3200, tracker_every = 1, limiter_every = 1, command_delay = d))
end
println("   the same at other steps, delay 0 and 7.5 ms")
for h_step in (10.0, 20.0, 100.0, 200.0), d in (0, 24)
    line(@sprintf("step %5.1f m delay %5.3f ms", h_step, 1000d / 3200),
         run_plain(; h = 1 / 3200, tracker_every = 1, limiter_every = 1, command_delay = d, h_step, h_ref = 1000 + h_step))
end

println("\n== C. tracker and limiter both at 50 Hz, the limiter's ticks offset from the tracker's")
for phase in (0, 1, 2, 3, 4, 6)
    line(@sprintf("limiter %4.1f ms after the tracker", 2.5phase), run_plain(; tracker_every = 8, limiter_every = 8, limiter_phase = phase))
end

println("\n== D. the chapter's rates, 200 Hz / 200 Hz, under larger steps")
for h_step in (50.0, 100.0, 200.0, 400.0)
    line(@sprintf("step %5.1f m", h_step), run_plain(; tracker_every = 2, limiter_every = 2, h_step, h_ref = 1000 + h_step, t_end = 240.0))
end

println("\n== E. the 50 Hz tracker behind a 200 Hz limiter, other elevator rates; and with no limiter")
for rate in (0.5, 1.0, 1.5, 2.0, 3.0, 5.0)
    line(@sprintf("elevator rate %.1f rad/s", rate), run_plain(; rates = SVector(rate, 0.5)))
end
for (label, every) in (("200 Hz", 2), ("50 Hz", 8), ("25 Hz", 16), ("10 Hz", 40))
    line("no limiter, tracker at $label, 50 m step", run_plain(; tracker_every = every, limited = false))
    line("no limiter, tracker at $label, 1 m step", run_plain(; tracker_every = every, limited = false, h_step = 1.0, h_ref = 1001.0))
end
line("tracker 10 Hz, limiter 10 Hz, 1 m step", run_plain(; tracker_every = 40, limiter_every = 40, h_step = 1.0, h_ref = 1001.0))
line("tracker 10 Hz, limiter 200 Hz, 1 m step", run_plain(; tracker_every = 40, limiter_every = 2, h_step = 1.0, h_ref = 1001.0))
