# p05's tour, every base tick over [65.15, 65.35]: the selected elevator, its change, the change of the
# law's state-feedback part -K_fbk (x_meas - x_trim), and the tick's kind. Run after p05 in one process:
# julia --startup-file=no --project=docs -e 'include("p05_transient.jl"); include("p05b_ticks.jl")'
fb(F, k) = -sum(values(law_terms(F, k)))
println("== tour, every base tick over [65.15, 65.35]")
for k in eachindex(T.t)
    65.15 <= T.t[k] <= 65.35 && on_grid(T.t[k], 200) || continue
    j = findlast(t -> t < T.t[k] - 1e-9 && on_grid(t, 200), T.t)
    kind = on_grid(T.t[k], 10) ? "air+INS+IMU" : on_grid(T.t[k], 50) ? "INS+IMU" : "IMU"
    @printf("  t %.3f %-11s %-7s sel %.5f Δ %+.5f | tracker %.5f | -K_fbk Δx Δ %+.5f\n", T.t[k], kind, T.mode[k],
            T.δe[k], T.δe[k] - T.δe[j], T.δe_tracker[k], fb(T, k) - fb(T, j))
end
ks = w(T, 64.0, 65.2)
slope = (fb(T, ks[end]) - fb(T, ks[1])) / (T.t[ks[end]] - T.t[ks[1]])
@printf("state-feedback part's mean slope over [64.0, 65.2): %+.4f rad/s; times Tt = 0.02 s: %+.5f rad\n", slope, slope * 0.02)
@printf("selected command's mean slope over [64.0, 65.2): %+.4f rad/s\n", (T.δe[ks[end]] - T.δe[ks[1]]) / (T.t[ks[end]] - T.t[ks[1]]))
ks = w(T, 65.2, 65.3)
@printf("state-feedback part's mean slope over [65.2, 65.3): %+.4f rad/s\n", (fb(T, ks[end]) - fb(T, ks[1])) / (T.t[ks[end]] - T.t[ks[1]]))
