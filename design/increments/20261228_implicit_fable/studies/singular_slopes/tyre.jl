# Rule as in mid.jl: a case fails if Rodas5P passes 10 tolerances where BS3 does not. The same release at 0.5 s.
include("pre2.jl")
held(u) = u < 0.5
brake(x) = SVector(-20x[1], -20x[2], x[2])
tyre(den) = (x, u, t) -> held(u) ? brake(x) : SVector(1.0, -8atan(x[2], den(x)), x[2])
coulomb(x, u, t) = held(u) ? brake(x) : (n = sqrt(x[1]^2 + x[2]^2); SVector(1.0 - 0.5x[1] / n, -0.5x[2] / n, x[2]))
smooth(x, u, t) = held(u) ? brake(x) : (n = sqrt(x[1]^2 + x[2]^2 + 1e-6); SVector(1.0 - 0.5x[1] / n, -0.5x[2] / n, x[2]))
M = Any[
 ("tyre side force -8 atan(w, u)", tyre(x -> x[1]), 1//100),
 ("the same, h_max = 1 ms", tyre(x -> x[1]), 1//1000),
 ("the same, u smoothed at 1e-3 m/s", tyre(x -> sqrt(x[1]^2 + 1e-6)), 1//100),
 ("Coulomb friction 0.5 v/|v|", coulomb, 1//100),
 ("the same, |v| smoothed at 1e-3 m/s", smooth, 1//100),
]
(name, g, h_max) = M[parse(Int, ARGS[1])]
h(n) = n < 50 ? 0.0 : 1.0
function run(g, x0, alg)
    map((0.55, 1.0)) do t_end
        s = Simulation(rig(g, x0, h); h_max, Δt_base = 1//100, h_min = 1//10^12, algorithm = alg); init!(s)
        run!(s; t_end); collect(state(s, "c"))
    end
end
for tol in (1e-3, 1e-6), (when, i) in (("50 ms after", 1), ("0.5 s after", 2))
    bad, worst, wb = Float64[], (0.0, 0.0, 0.0), 0.0
    for e in 4:1:16
        δ = 10.0^-e; x0 = SVector(δ, δ, 0.0) .* exp(10)
        ref = run(g, x0, DP5(1e-10, 1e-15))[i]; x = run(g, x0, Rodas5P(tol, 1e-3tol))[i]; b = run(g, x0, BS3(tol, 1e-3tol))[i]
        d, db = dist(x, ref, tol), dist(b, ref, tol)
        d > 10 && db <= 10 && push!(bad, δ); wb = max(wb, db)
        d > worst[1] && (worst = (d, δ, maximum(abs.(x .- ref))))
    end
    @printf("%-34s %.0e %s: bad %2d of 13, worst %.2g tol at %.0e, %.1e absolute; BS3 worst %.2g\n", name, tol, when, length(bad), worst..., wb)
end
