# Work against achieved error, measured at instants every method lands on, and mid-step through the interpolant.
include("problems.jl"); using .Problems
using OrdinaryDiffEqRosenbrock, OrdinaryDiffEqSDIRK, OrdinaryDiffEqFIRK, OrdinaryDiffEqCore, SciMLBase, Printf
using OrdinaryDiffEqCore: derivative_discontinuity!
const NLAND = 16
function run(q, alg, tol; dense=true)
    prob = ODEProblem(q.f!, copy(q.u0), q.tspan, copy(q.p0))
    integ = init(prob, alg; reltol=tol, abstol=tol*1e-3*q.atol, save_everystep=false, dense=false, maxiters=400_000)
    span = q.tspan[2]-q.tspan[1]
    lands = q.name == "robertson" ? [10.0^(k/3) for k in 0:15] : [q.tspan[1]+span*k/NLAND for k in 1:NLAND]
    ticks = q.tick === nothing ? Float64[] : [q.tspan[1]+k*q.tick for k in 1:round(Int, span/q.tick)]
    stops = sort(unique(round.(vcat(lands, ticks); digits=9)))
    mids = [(l+m)/2 for (l,m) in zip([q.tspan[1]; lands[1:end-1]], lands)]
    out = Vector{Float64}[]; mid = Vector{Float64}[]; mi = 1
    q.tick === nothing || (q.upd!(integ.p, integ.u, 0.0); derivative_discontinuity!(integ, true))
    for s in stops
        s > integ.t || continue
        add_tstop!(integ, s)
        while integ.t < s
            step!(integ)
            integ.sol.retcode in (ReturnCode.Default, ReturnCode.Success) || return nothing
            while mi ≤ length(mids) && mids[mi] ≤ integ.t
                push!(mid, mids[mi] == integ.t ? copy(integ.u) : integ(mids[mi])); mi += 1
            end
        end
        any(l -> abs(l-s) < 1e-8, lands) && push!(out, copy(integ.u))
        if !isempty(ticks) && any(k -> abs(k-s) < 1e-8, ticks) && s < q.tspan[2]-1e-9
            q.upd!(integ.p, integ.u, s); derivative_discontinuity!(integ, true)
        end
    end
    reduce(hcat, out), reduce(hcat, mid), integ.stats
end
ALGS = ["Rosenbrock23"=>(Rosenbrock23(),3), "Rodas23W"=>(Rodas23W(max_jac_age=1),5), "Rodas3P"=>(Rodas3P(),5), "Rodas4P2"=>(Rodas4P2(),6), "Rodas4PW"=>(Rodas4PW(max_jac_age=1),8),
  "Rodas4"=>(Rodas4(),6), "Rodas5P"=>(Rodas5P(),8), "Rodas5Pe"=>(Rodas5Pe(),8), "Rodas6P"=>(Rodas6P(),19), "TRBDF2"=>(TRBDF2(),0), "KenCarp4"=>(KenCarp4(),0), "Kvaerno5"=>(Kvaerno5(),0), "RadauIIA5"=>(RadauIIA5(),0)]
names_ = split(ARGS[1], ",")
io = open(ARGS[2], "w")
for q in PROBLEMS
    q.name in names_ || continue
    (ref, rmid, _) = run(q, Rodas5P(), 1e-12)
    r2 = run(q, RadauIIA5(), 1e-11)
    N = length(q.u0); sc = [max(maximum(abs, ref[i,:]), 1e-12) for i in 1:N]
    er(o, r) = maximum(maximum(abs.(o[i,:]-r[i,:]))/sc[i] for i in 1:N)
    println(io, "ref ", q.name, " ", N, " ", r2 === nothing ? NaN : er(r2[1], ref), " ", r2 === nothing ? NaN : er(r2[2], rmid))
    passes = cld(N+1, 8)
    for (n, (a, S)) in ALGS, k in 2:9
        r = try run(q, a, 10.0^-k) catch e; nothing end
        r === nothing && (println(io, "bad ", q.name, " ", n, " ", k); continue)
        (o, m, s) = r
        att = s.naccept + s.nreject
        fe = S > 0 ? att*S : s.nf
        nJ = S > 0 ? s.naccept : s.njacs
        println(io, "row ", q.name, " ", n, " ", k, " ", er(o,ref), " ", er(m,rmid), " ", s.naccept, " ", s.nreject, " ", fe, " ", nJ, " ", passes, " ", s.nw)
        flush(io)
    end
end
close(io)
