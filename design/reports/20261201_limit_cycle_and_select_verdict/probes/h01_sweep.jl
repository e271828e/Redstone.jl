# The design study, first pass: the weights alone, as Bryson excursions. For each candidate the
# design's fastest pole, the elevator loop's linear margins with the lag in it, the delay at which
# the describing function predicts the rate-limit cycle, and in the plain loop on the true state at
# 200 Hz / 200 Hz the 50 m step's figures and the added delay it tolerates on that step.
include(joinpath(@__DIR__, "h_common.jl"))
println("δe    θ,γ   q    | pole    K_q    K_θ     K_h    | ωc    PM   GM   lin.delay  ReLmin  DF.delay | peak     settle  Vexc  | margin 200/200, 50/200")
for δe in (0.2, 0.15, 0.1, 0.07, 0.05), angle in (0.05, 0.1), q in (0.2, 0.5, 1.0)
    e = merge(present, (; δe, θ = angle, γ = angle, q))
    g = gains_of(e); m = linear_margins(g); s = step_response(g; tracker_every = 2, limiter_every = 2)
    @printf("%.2f  %.2f  %.1f  | %6.1f %6.3f %6.3f %7.4f | %5.1f %4.0f %4.1f %6.0f ms %7.2f %6.1f ms | %8.3f %5.1f s %5.2f | %3.0f ms %3.0f ms\n",
            δe, angle, q, real(design_poles(g)[1]), g.K_fbk[1, 4], g.K_fbk[1, 3], g.K_fbk[1, 5], m.ωc, m.pm, m.gm, m.delay, m.re_min, m.df_delay,
            s.peak, s.settle, s.V_exc, delay_margin(g; tracker_every = 2, limiter_every = 2), delay_margin(g; tracker_every = 8, limiter_every = 2))
end
