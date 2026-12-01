# The tour's kink near 66 s: with and without the handover to the tracker at 65 s; and the log's spacing.
include(joinpath(@__DIR__, "common.jl"))
base = flight_modes(solution, linearization)
tour = Any[pull_writes()..., (30.0, "mode" => CASCADE), (60.0, "h_ref" => 1050.0), (65.0, "mode" => TRACKER),
           (120.0, "mode" => CASCADE), (150.0, "mode" => TRACKER), (180.0, "mode" => MANUAL)]
no_handover = Any[pull_writes()..., (30.0, "mode" => CASCADE), (60.0, "h_ref" => 1050.0)]
for (label, writes, t_end) in (("tour", tour, 190.0), ("cascade only", no_handover, 100.0))
    sim = fly(base, writes; t_end)
    t, h = logged_times(sim), logged_signal(sim, "plant", :h)
    at_t(ts) = h[argmin(abs.(t .- ts))]
    w = (t .>= 65.2) .& (t .< 75)
    k = argmin(h[w])
    @printf("%-13s h: 64 %.3f 65.2 %.3f 66 %.3f 67 %.3f 68 %.3f 70 %.3f | min [65.2,75) %.3f at %.3f\n", label,
            at_t(64), at_t(65.2), at_t(66), at_t(67), at_t(68), at_t(70), h[w][k], t[w][k])
    # local max before the min
    w2 = (t .>= 60) .& (t .< 75)
    hs, ts = h[w2], t[w2]
    kmax = findfirst(i -> 1 < i < length(hs) && hs[i] >= hs[i-1] && hs[i] > hs[i+1], eachindex(hs))
    kmax === nothing || @printf("    first local max after 60: %.3f at %.3f\n", hs[kmax], ts[kmax])
    if label == "tour"
        dt = diff(t)
        for (a, b) in ((0, 1), (29, 31), (64, 66), (114, 116), (115, 120), (119, 121), (145, 150), (149, 151), (179, 181), (189, 190))
            m = (t[2:end] .>= a) .& (t[2:end] .< b)
            @printf("    spacing over [%g, %g): min %.4f max %.4f\n", a, b, minimum(dt[m]), maximum(dt[m]))
        end
        ch = findall(i -> dt[i] != dt[i-1], 2:length(dt))
        println("    spacing changes at t = ", [t[i+1] for i in ch][1:min(end, 10)])
    end
end
# The cascade's own climb from trim (the page's first figure): local max and min after the step.
sim = fly(base, Any[(5.0, "h_ref" => 1050.0)]; start = CASCADE, t_end = 40.0)
t, h = logged_times(sim), logged_signal(sim, "plant", :h)
w = (t .>= 5) .& (t .< 20)
hs, ts = h[w], t[w]
kmax = findfirst(i -> 1 < i < length(hs) && hs[i] >= hs[i-1] && hs[i] > hs[i+1], eachindex(hs))
kmin = findfirst(i -> i > kmax && hs[i] <= hs[i-1] && hs[i] < hs[i+1], eachindex(hs))
@printf("first figure, cascade: local max %.3f at %.3f (%.3f after step), local min %.3f at %.3f\n", hs[kmax], ts[kmax], ts[kmax]-5, hs[kmin], ts[kmin])
