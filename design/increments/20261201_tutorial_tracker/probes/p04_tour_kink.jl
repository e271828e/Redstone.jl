# The tour's altitude after the handover to the tracker at 65.2 s, design B against the old weights.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))
const old_qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.05, θ = 0.05, q = 0.2, h = 20.0))
base = flight_modes(solution, linearization)
old = Group(base; children = merge(base.children, (tracker = probe_tracker(linearization; gains = lqr_gains(linearization; qx = old_qx)),)))
tour_writes = Any[pull_writes()..., (30.0, "mode" => CASCADE), (60.0, "h_ref" => 1050.0), (65.0, "mode" => TRACKER),
                  (120.0, "mode" => CASCADE), (150.0, "mode" => TRACKER), (180.0, "mode" => MANUAL)]
for (label, model) in (("B", base), ("old", old))
    tour = fly(model, tour_writes; start = MANUAL, t_end = 100.0)
    t, h = logged_times(tour), logged_signal(tour, "plant", :h)
    at(ts) = h[findfirst(==(ts), t)]
    w = window(tour, 65.2, 75)
    k = argmin(h[w])
    @printf("%-4s h: 65.2 %.3f 66 %.3f 67 %.3f 68 %.3f 70 %.3f 75 %.3f | min over [65.2,75) %.3f at %.2f | peak %.3f at %.2f\n", label,
            at(65.2), at(66.0), at(67.0), at(68.0), at(70.0), at(75.0), h[w][k], t[w][k], maximum(h), t[argmax(h)])
    for (a, b) in ((64.7, 65.2), (65.2, 65.7), (65.7, 66.5), (66.5, 68), (68, 70), (70, 75))
        ww = window(tour, a, b)
        @printf("     climb rate [%.1f, %.1f) %.3f m/s\n", a, b, (h[ww][end] - h[ww][1]) / (t[ww][end] - t[ww][1]))
    end
end
