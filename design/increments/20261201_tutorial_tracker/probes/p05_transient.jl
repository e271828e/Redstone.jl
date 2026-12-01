# The move of the selected elevator after the handover to the tracker at 65.2 s: tick by tick over
# [65.0, 66.0], split between the air data's ticks and the others, against the same phase of the
# climb under the tracker with no handover (`by_tracker`, 5.2 s after its step), with the tracker's
# law split by measurement through K_fbk. Read-only on the worktree:
# julia --startup-file=no --project=docs p05_transient.jl
using Printf
import Redstone: Simulation, trim!, set, linearize, init!, step!, stage!, run!, override, series, reads, get_output,
    get_output_face, at
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, flight_modes, manual, lqr_gains,
    MANUAL, CASCADE, TRACKER

aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
solution = trim!(aircraft, level_flight(); baseline = set()).solution
linearization = linearize(aircraft, longitudinal_taps())
K = lqr_gains(linearization).K_fbk
x₀ = linearization.x₀

function readout(sim)
    columns = series(sim, reads(mode = get_output("selection/latch"), δe = get_output("selection/select_δe"),
                                δe_tracker = get_output("tracker/u_unpack", :out1), δe_cascade = get_output("cascade/q_ctl", :u),
                                V = get_output("sensing/air_data/V_meas"), γ = get_output("sensing/ins/γ_meas"),
                                θ = get_output("sensing/ins/θ_meas"), q = get_output("sensing/imu/q_meas"),
                                h = get_output("sensing/air_data/h_meas"), h_true = get_output("plant", :h)))
    columns
end

# The tour, as the page flies it.
tour = Simulation(flight_modes(solution, linearization); Δt_frame = 1//400, Δt_base = 1//200)
init!(tour, manual(solution))
let t_now = 0
    for (t, write) in (5 => "δe_pilot" => solution.δe - 0.02, 7 => "δe_pilot" => solution.δe, 30 => "mode" => CASCADE,
                       60 => "h_ref" => 1050.0, 65 => "mode" => TRACKER, 120 => "mode" => CASCADE,
                       150 => "mode" => TRACKER, 180 => "mode" => MANUAL)
        step!(tour; t_plus = t - t_now); stage!(tour, write); t_now = t
    end
end
run!(tour; t_end = 190)
T = readout(tour)

# The tracker's climb with no handover: the mode in the condition, the step at 5 s.
climb = Simulation(flight_modes(solution, linearization); Δt_frame = 1//400, Δt_base = 1//200)
init!(climb, override(manual(solution), set(u = (mode = TRACKER,))))
step!(climb; t_plus = 5); stage!(climb, "h_ref" => 1050.0); run!(climb; t_end = 120)
C = readout(climb)

on_grid(t, rate) = isapprox(rate * t, round(rate * t); atol = 1e-6)
law_terms(F, k) = (V = K[1, 1] * (F.V[k] - x₀[1]), γ = K[1, 2] * (F.γ[k] - x₀[2]), θ = K[1, 3] * (F.θ[k] - x₀[3]),
                   q = K[1, 4] * (F.q[k] - x₀[4]), h = K[1, 5] * (F.h[k] - x₀[5]))

# Changes of `column` at the base ticks in [t_from, t_to), split by the air data's ticks.
function split_changes(F, column, t_from, t_to)
    ks = [k for k in 2:length(F.t) if t_from <= F.t[k] < t_to && on_grid(F.t[k], 200)]
    air = [column[k] - column[k - 1] for k in ks if on_grid(F.t[k], 10)]
    other = [column[k] - column[k - 1] for k in ks if !on_grid(F.t[k], 10)]
    (air = air, other_max = maximum(abs, other), other_mean = sum(other) / length(other), n_other = length(other))
end

println("== tour, selected δe at the air data's ticks over [65.0, 66.0], and the h term's step there")
for k in eachindex(T.t)
    65.0 <= T.t[k] < 66.0 && on_grid(T.t[k], 10) || continue
    j = findlast(<(T.t[k] - 1e-9), T.t)
    @printf("  t %.2f mode %-7s δe %.5f  Δδe %+.5f   tracker Δ %+.5f   h term Δ %+.5f  (Δh_meas %+.3f m)\n",
            T.t[k], T.mode[k], T.δe[k], T.δe[k] - T.δe[j], T.δe_tracker[k] - T.δe_tracker[j],
            law_terms(T, k).h - law_terms(T, j).h, T.h[k] - T.h[j])
end
s = split_changes(T, T.δe, 65.21, 66.0)
@printf("tour, selected δe over (65.2, 66.0): other ticks largest %.5f, mean %+.6f over %d; air ticks %s\n",
        s.other_max, s.other_mean, s.n_other, string(round.(s.air; digits = 5)))
w(F, a, b) = findall(t -> a <= t < b, F.t)
@printf("tour, selected δe: mean over [65.0, 65.2) %.5f, over [65.2, 65.3) %.5f, over [65.3, 66.0) %.5f\n",
        (sum(T.δe[w(T, a, b)]) / length(w(T, a, b)) for (a, b) in ((65.0, 65.2), (65.2, 65.3), (65.3, 66.0)))...)

println("== no handover: by_tracker at the same phase, 5.2 s after its step, [10.0, 11.0]")
for k in eachindex(C.t)
    10.0 <= C.t[k] < 11.0 && on_grid(C.t[k], 10) || continue
    j = findlast(<(C.t[k] - 1e-9), C.t)
    @printf("  t %.2f δe %.5f  Δδe %+.5f   h term Δ %+.5f  (Δh_meas %+.3f m)\n",
            C.t[k], C.δe[k], C.δe[k] - C.δe[j], law_terms(C, k).h - law_terms(C, j).h, C.h[k] - C.h[j])
end
s = split_changes(C, C.δe, 10.0, 11.0)
@printf("by_tracker over [10.0, 11.0): other ticks largest %.5f, mean %+.6f over %d\n", s.other_max, s.other_mean, s.n_other)
@printf("climb rates: tour at 65.2 s %.2f m/s, by_tracker at 10.2 s %.2f m/s\n",
        (T.h_true[findfirst(>=(65.3), T.t)] - T.h_true[findfirst(>=(65.1), T.t)]) / 0.2,
        (C.h_true[findfirst(>=(10.3), C.t)] - C.h_true[findfirst(>=(10.1), C.t)]) / 0.2)

println("== the standby gap before the handover, [64.0, 65.2): tracker minus selected")
gap = T.δe_tracker .- T.δe
for (a, b) in ((64.0, 64.6), (64.6, 65.2))
    ks = w(T, a, b)
    @printf("  [%.1f, %.1f): mean %+.5f, min %+.5f, max %+.5f\n", a, b, sum(gap[ks]) / length(ks), extrema(gap[ks])...)
end
# The gap by phase within the air data's period: the base ticks just after an air data tick against the rest.
ks = [k for k in w(T, 64.0, 65.2) if on_grid(T.t[k], 200)]
phase(k) = round(Int, mod(T.t[k] * 200, 20))
for p in (0, 1, 2, 4, 8, 12, 19)
    sel = [k for k in ks if phase(k) == p]
    @printf("  base tick %2d after an air data tick: mean gap %+.5f over %d\n", p, sum(gap[sel]) / length(sel), length(sel))
end
# The law's terms' mean slope over the climb before the handover, for a ramp lag of Tt times it.
ks = w(T, 64.0, 65.2)
for name in (:V, :γ, :θ, :q, :h)
    terms = [getfield(law_terms(T, k), name) for k in ks]
    @printf("  %s term over [64.0, 65.2): from %+.5f to %+.5f, std of its changes %.5f\n", name, terms[1], terms[end],
            sqrt(sum(abs2, diff(terms)) / (length(terms) - 1)))
end
