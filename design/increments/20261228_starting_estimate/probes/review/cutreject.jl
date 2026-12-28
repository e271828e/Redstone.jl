# Is a stopped run a prefix but for its last step where the cut attempt is rejected? No estimate enters it.
include("head.jl")
for t0 in (0,), alg in (BS3(), DP5()), t_end in (0.62, 0.55, 0.7)
    rig = Group((; c = Vec((t, x) -> SVector(t < 0.5 ? 0.0 : 300.0) - x, SVector(1.0))))
    make() = Simulation(rig; h_max = 1, h_min = 1//10^6, algorithm = alg)
    ts(s) = series(s, reads()).t
    w = make(); init!(w; t0); run!(w; t_end = 2.0)
    s = make(); init!(s; t0); run!(s; t_end)
    a, b = ts(w), ts(s); n = something(findfirst(i -> a[i] != b[i], 1:min(length(a), length(b))), 0)
    println(nameof(typeof(alg)), " t_end $t_end: ", length(b), " rows, the first that differs ", n, "  whole ", round.(a[1:min(end,6)]; digits = 5), "  stopped ", round.(b[1:min(end,6)]; digits = 5))
end
