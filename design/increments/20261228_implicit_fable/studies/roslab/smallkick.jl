# Question 6: kicks near the tolerance, which the error test lets pass. Overshoot in tolerances, per interpolant. Then the work of one attempt.
include("common.jl")
import .StiffModels as S
src = read(joinpath(@__DIR__, "dense.jl"), String)
a = findfirst("\"\"\"\nA second-order", src)[1]; b = findfirst("for n in (\"ROS34PW2\"", src)[1]-1; include_string(Main, src[a:b])
hermite(r, f1, θ) = @. (1-θ)*r.x0 + θ*r.x1 + θ*(θ-1)*((1-2θ)*(r.x1-r.x0) + (θ-1)*r.h*r.f0 + θ*r.h*f1)
quad(r, f1, θ) = @. r.x1 + (θ-1)*r.h*f1 + (θ-1)^2*(r.x0 - r.x1 + r.h*f1)
own(d, r, θ) = (w = d(θ); x = copy(r.x0); for i in eachindex(w); w[i] == 0 || (x .+= w[i] .* r.U[i]); end; x)
println("rtol 1e-3, lambda 1e5, tick 10 ms, 20 ticks: the kick in tolerances; largest swing of the fast state outside its two ends, in tolerances, per interpolant; rejections per tick")
for K in (1.1e-3, 2.2e-3, 5.5e-3, 1.1e-2, 1.1e-1), m in ("ode23s", "Rodas23W", "ROS34PW2", "ROS34PRw", "Rodas4P2", "Rodas4PW", "Rodas5P")
    P = adapt("k", () -> S.KICKPROBE(; wf=1e5, Ts=0.01, K, nticks=20)); T = M.tab(m); r = M.solve(P, T; record=true)
    d = dense_of(T); sw = Dict(k => 0.0 for k in ("hermite", "quad", "own")); lh = 0.0
    for z in r.recs
        f1 = similar(z.x1); P.f!(f1, z.x1, z.u, z.t + z.h); tol = 1e-6 + 1e-3*max(abs(z.x0[2]), abs(z.x1[2])); lo, hi = minmax(z.x0[2], z.x1[2])
        z.first && (lh = max(lh, 1.3e5*z.h))
        for θ in 0.02:0.02:0.98, (k, y) in (("hermite", hermite(z, f1, θ)), ("quad", quad(z, f1, θ)), ("own", own(d, z, θ)))
            sw[k] = max(sw[k], (y[2] - hi)/tol, (lo - y[2])/tol)
        end
    end
    @printf("kick %6.1f  %-9s lambda h %7.1f  hermite %8.2f  quad %8.2f  own %7.2f   rej/tick %.1f\n", K/1.1e-3, m, lh, sw["hermite"], sw["quad"], sw["own"], r.st.rej/20)
end
println("\nWork of an attempt: evaluations with the one at the start, solves; and what a rejection wastes")
for T in M.METHODS; @printf("%-10s order %d  evaluations %d  solves %d  | wasted: %d evaluations, 1 factorization, %d solves\n", T.name, T.p, T.fresh, M.nstages(T), T.fresh-1, M.nstages(T)); end
