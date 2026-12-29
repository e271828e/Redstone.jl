# One period of a Model at a Dual under Rodas5P against central differences of the same step (dual_model_uses.md's `flow`).
src = read("c_dual.jl", String); include_string(Main, src[1:first(findfirst("for (name, c, p)", src))-1])
one(c, T, alg, p) = (m = Model(root(c), T; Δt_base = 1//100, h_max = 1//100, algorithm = alg); init!(m, p); fly!(m, 0.01); copy(m.executor.xbuf))
for (name, c, p) in (("pendulum c=500", Pend(500.0), [1.0, 0.0, 0.5]), ("cubic drag c=1e4", Drag(1e4), [0.2, 0.9, 0.5]), ("cubic drag c=1e2", Drag(1e2), [0.2, 0.9, 0.5])), (an, alg) in (("RK4", RK4()), ("fixed Rodas5P", Fixed(Rodas5P())))
    an == "RK4" && c isa Drag && c.c > 1e3 && continue
    x = one(c, D, alg, point(sd(p[1], 1), sd(p[2], 2), sd(p[3], 3)))
    J = [ForwardDiff.partials(x[i], j) for i in 1:2, j in 1:3]
    h = 1e-5; F = hcat([(e = (1:3 .== j) .* h; (one(c, Float64, alg, point((p + e)...)) - one(c, Float64, alg, point((p - e)...))) / 2h) for j in 1:3]...)
    println(rpad(name, 17), rpad(an, 14), " largest gap ", round(maximum(abs, J - F); sigdigits = 2), "\n   Dual  ", round.(J; sigdigits = 5), "\n   step  ", round.(F; sigdigits = 5))
end
