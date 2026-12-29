# The partials of adaptive Rodas5P against differences of runs at 1e-12, over one period and over 0.2 s.
src = read("c_dual.jl", String); include_string(Main, src[1:first(findfirst("for (name, c, p)", src))-1])
go(c, T, alg, p, t) = (m = Model(root(c), T; Δt_base = 1//100, h_max = 1//100, h_min = 1//10^9, algorithm = alg); init!(m, p); fly!(m, t); copy(m.executor.xbuf))
for (name, c, p) in (("pendulum c=500", Pend(500.0), [1.0, 0.0, 0.5]), ("cubic drag c=1e2", Drag(1e2), [0.2, 0.9, 0.5]), ("cubic drag c=1e4", Drag(1e4), [0.2, 0.9, 0.5])), t in (0.01, 0.2)
    tight = Rodas5P(; reltol = 1e-12, abstol = 1e-14); h = 1e-5
    F = hcat([(e = (1:3 .== j) .* h; (go(c, Float64, tight, point((p + e)...), t) - go(c, Float64, tight, point((p - e)...), t)) / 2h) for j in 1:3]...)
    for tol in (1e-3, 1e-6)
        x = go(c, D, Rodas5P(; reltol = tol, abstol = tol / 1000), point(sd(p[1], 1), sd(p[2], 2), sd(p[3], 3)), t)
        J = [ForwardDiff.partials(x[i], j) for i in 1:2, j in 1:3]
        @printf("%-17s t=%.2f reltol %.0e  largest |ΔJ| %.1e of largest |J| %.1e, so %.3g reltol units; worst entry relative %.1e\n", name, t, tol, maximum(abs, J - F), maximum(abs, F), maximum(abs, J - F) / maximum(abs, F) / tol, maximum(abs.(J - F) ./ abs.(F)))
    end
end
