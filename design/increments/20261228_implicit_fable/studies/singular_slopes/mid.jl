# Rule, set before the run: near.jl's. A case fails if Rodas5P passes 10 tolerances where BS3 does not.
# Brakes, a rate of 20/s, hold the body for 0.5 s. The tick there releases it and pushes at 1 m/s².
# x0 is chosen so that it arrives at the release with a speed near δ.
include("pre2.jl")
held(u) = u < 0.5
M = Any[
 ("force -0.1 atan(w, u) once released", (x, u, t) -> held(u) ? -20x : SVector(1.0, -0.1atan(x[2], x[1])), 2),
 ("force -5q̄ atan(w, u)", (x, u, t) -> (q = 0.6(x[1]^2 + x[2]^2); (held(u) ? -20x : SVector(1.0, 0.0)) - SVector(0.0, 5q * atan(x[2], x[1]))), 2),
 ("vane lag 1e-2 s, force by q̄ and the vane", (x, u, t) -> (q = 0.6(x[1]^2 + x[2]^2); v̇ = held(u) ? -20SVector(x[1], x[2]) : SVector(1.0, -5q * x[3]); SVector(v̇..., (atan(x[2], x[1]) - x[3]) / 1e-2)), 3),
]
(name, g, k) = M[parse(Int, ARGS[1])]
h(n) = n < 50 ? 0.0 : 1.0
for tol in (1e-3, 1e-6)
    bad, worst, wb = Float64[], (0.0, 0.0, 0.0), 0.0
    for e in 4:0.5:16
        δ = 10.0^-e; v0 = δ * exp(10); x0 = k == 2 ? SVector(v0, v0) : SVector(v0, v0, π / 4)
        ref = go(g, x0, h, DP5(1e-11, 1e-16))[1]
        x = go(g, x0, h, Rodas5P(tol, 1e-3tol))[1]; b = go(g, x0, h, BS3(tol, 1e-3tol))[1]
        d, db = dist(x, ref, tol), dist(b, ref, tol)
        d > 10 && db <= 10 && push!(bad, δ); wb = max(wb, db)
        d > worst[1] && (worst = (d, δ, maximum(abs.(x .- ref))))
    end
    @printf("%s %.0e: bad %d of 25 %s worst %.2g tol at %.0e, %.1e absolute; BS3 worst %.2g\n", name, tol, length(bad), isempty(bad) ? "" : @sprintf("(%.0e to %.0e)", first(bad), last(bad)), worst..., wb)
end
