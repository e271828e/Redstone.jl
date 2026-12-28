# Extended-precision references at the ticks (or at 200 equal instants) for the tight tolerances.
include("common.jl")
using DoubleFloats, OrdinaryDiffEqFIRK
import OrdinaryDiffEqFIRK.SciMLBase: ODEProblem, solve
"The problem with stops at 200 equal instants where it has no ticks."
gridded(P) = P.period > 0 ? P : M.Prob(; (f => getfield(P, f) for f in fieldnames(M.Prob))..., period=P.tend/200)
function extref(P, rt; alg=RadauIIA9())
    x = Double64.(P.x0); u = copy(P.u0); out = [copy(x)]
    for k in 0:M.nticks(P)-1
        P.tick!(u, Float64.(x), k*P.period, k); uu = copy(u)
        s = solve(ODEProblem((d, y, p, t) -> P.f!(d, y, uu, t), x, (Double64(k*P.period), Double64((k+1)*P.period))), alg; reltol=rt, abstol=rt*1e-3, save_everystep=false, maxiters=10^6)
        string(s.retcode) == "Success" || return nothing
        x = s.u[end]; push!(out, copy(x))
    end
    out
end
if abspath(PROGRAM_FILE) == @__FILE__
    import OrdinaryDiffEqRosenbrock as R
    dist(a, b, rt, at) = maximum(maximum(Float64.(abs.(p - q) ./ (at .+ rt .* abs.(p)))) for (p, q) in zip(a, b))
    @time Threads.@threads :greedy for Q in [q for q in allprobs if length(q.x0) <= 20]
        P = gridded(Q)
        try
            w = @elapsed a = extref(P, Double64(1e-14); alg=R.Rodas5P()); b = extref(P, Double64(1e-13); alg=R.Rodas5P()); c = extref(P, Double64(1e-17))
            a === nothing && (println(P.name, " failed"); continue)
            serialize("refs2/$(P.name).jls", [Float64.(v) for v in a])
            r = M.solve(P, M.tab("Rodas5P"); rt=1e-11, at=1e-12, maxatt=3_000_000); own = Dict(zip(r.ts, r.xs)); o = [own[k*P.period] for k in 1:length(a)-1]
            @printf("%-14s %5.1f s  in units of the 1e-10 tolerance: from rtol 1e-13 %.1e, from RadauIIA9 at 1e-17 %.1e; the first study's reference in units of the 1e-6 one %.1e\n",
                P.name, w, b === nothing ? NaN : dist(a, b, 1e-10, 1e-13), c === nothing ? NaN : dist(a, c, 1e-10, 1e-13), dist(a[2:end], o, 1e-6, 1e-9)); flush(stdout)
        catch ex; println(P.name, " ", first(sprint(showerror, ex), 200)); flush(stdout) end
    end
end
