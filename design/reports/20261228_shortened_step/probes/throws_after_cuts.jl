include("common.jl")
quick(on, λ) = Scalar((t, x) -> (sqrt(x); t < on ? 0.0 : -λ * x), 1.0)
const R = (:now, :sliver, :simple, :bounded)
function outcome(rule, on, λ, alg, gap; cut = true, t_end = 1.0 + 3 / λ)   # x stays above exp(-3) of its start
    try
        f = fly(rule, rig(quick(on, λ)), alg; h_max = 1, t_end, land_at = cut ? (0:gap:1) : ())
        (:ok, f.acc + f.rej)
    catch e
        m = match(r"step from t = ([0-9.e-]+)", sprint(showerror, e)); t = parse(Float64, m[1])
        (abs(t - 1.0) < 1e-9 ? :first : t < 1 ? :before : :later, 0)
    end
end
for mk in (BS3, DP5)
    tally = Dict((r, o) => 0 for r in (R..., :uncut), o in (:ok, :first, :later, :before)); n = 0
    for on in 0.5:0.05:0.95, λ in (2.0, 5.0, 10.0, 20.0), tol in (1e-3, 1e-5, 1e-7), gap in (0.01, 0.002)
        n += 1; alg = mk(reltol = tol, abstol = tol / 1000)
        for r in R; tally[(r, outcome(r, on, λ, alg, gap)[1])] += 1; end
        tally[(:uncut, outcome(:now, on, λ, alg, gap; cut = false)[1])] += 1
    end
    println(mk, "  n=", n)
    for r in (R..., :uncut); println("  ", rpad(r, 8), join(("$o $(tally[(r, o)])" for o in (:ok, :first, :later, :before)), "  ")); end
end
