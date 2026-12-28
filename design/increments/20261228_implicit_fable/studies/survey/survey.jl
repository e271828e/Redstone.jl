# The survey. usage: julia -t 5 survey.jl out.csv [scenario regex] [method regex] [rtol list]
include("common.jl")
newton(; kw...) = OrdinaryDiffEqNonlinearSolve.NLNewton(; kw...)
const METHODS = Any[   # name, family, order, algorithm, add1 (needs one more f! per step without FSAL)
 ("BS3","explicit",3,BS3(),true), ("DP5","explicit",5,DP5(),true), ("Tsit5","explicit",5,Tsit5(),true),
 ("ROCK2","stabilized",2,ROCK2(),false), ("ROCK4","stabilized",4,ROCK4(),false),
 ("Rosenbrock23","rosenbrock",2,Rosenbrock23(autodiff=AD),true), ("Rosenbrock32","rosenbrock",3,Rosenbrock32(autodiff=AD),true),
 [(string(nameof(A)),"rosenbrock",o,A(autodiff=AD),false) for (A,o) in ((ROS2,2),(ROS2S,2),(ROS3P,3),(Rodas3,3),(Rodas3P,3),(Rodas23W,3),(ROS3PRL2,3),(Rodas4,4),(Rodas4P,4),(Rodas5P,5))]...,
 [(string(nameof(A)),"rosenbrock-W",o,A(autodiff=AD),false) for (A,o) in ((ROS34PW1a,3),(ROS34PW1b,3),(ROS34PW2,3),(ROS34PW3,4),(ROS34PRw,3))]...,
 [(string(nameof(A),"_J1"),"rosenbrock-W",o,A(autodiff=AD,max_jac_age=1),false) for (A,o) in ((ROS34PW1a,3),(ROS34PW1b,3),(ROS34PW2,3),(ROS34PW3,4),(ROS34PRw,3))]...,
 ("ImplicitEuler","sdirk",1,ImplicitEuler(autodiff=AD),false), ("Trapezoid","sdirk",2,Trapezoid(autodiff=AD),false),
 [(string(nameof(A)),"sdirk",o,A(autodiff=AD),true) for (A,o) in ((TRBDF2,2),(Kvaerno3,3),(KenCarp3,3),(Kvaerno4,4),(KenCarp4,4),(Kvaerno5,5),(ESDIRK54I8L2SA,5))]...,
 [(string(nameof(A),"_N"),"sdirk",o,A(autodiff=AD,nlsolve=newton(always_new=true)),true) for (A,o) in ((TRBDF2,2),(KenCarp3,3),(KenCarp4,4),(Kvaerno5,5))]...,
 # _S: Newton with one Jacobian and one factorization per step attempt, as a simple in-house method would do
 [(string(nameof(A),"_S"),"sdirk",o,A(autodiff=AD,nlsolve=newton(fast_convergence_cutoff=0)),true) for (A,o) in ((TRBDF2,2),(Kvaerno3,3),(KenCarp3,3),(Kvaerno4,4),(KenCarp4,4),(Kvaerno5,5),(ESDIRK54I8L2SA,5))]...,
 ("RadauIIA5","firk",5,RadauIIA5(autodiff=AD),false),
 ("QNDF","multistep",0,QNDF(autodiff=AD),false), ("FBDF","multistep",0,FBDF(autodiff=AD),false)]
const TOLS = [(1e-3,1e-6),(1e-6,1e-9),(1e-4,1e-7),(1e-2,1e-5),(1e-5,1e-8),(1e-7,1e-10),(1e-8,1e-11)]
const COLS = "scenario,n,nticks,method,family,order,reltol,abstol,retcode,naccept,nreject,nf_real,nf_step,nf_dual,njac,nW,nsolve,nnewton,nnewtfail,err,err_state,err_step,err_rng,err_rng_step,spt_med,spt_p90,spt_quiet,wall"

wn(u, v, rt, at) = abs.(u .- v) ./ (at .+ rt .* abs.(v))
hermite(ds, t) = begin                         # cubic Hermite is not enough: use the stored fine steps linearly in between a 4-point Lagrange
    i = clamp(searchsortedlast(ds.t, t), 2, length(ds.t) - 2); T = ds.t[i-1:i+2]; y = zero(ds.u[1])
    for a in 1:4; l = 1.0; for b in 1:4; a == b || (l *= (t - T[b]) / (T[a] - T[b])); end; y = y .+ l .* ds.u[i-2+a]; end; y end
function row(name, m, rt, at, ref; maxiters=5_000_000)
    con = Dict(SCENARIOS)[name]; ts = con()[4]
    r = run1(name, con, m[4], rt, at; maxiters)
    U = r.sol.u[1:min(200, end)]; s = r.s
    rng = maximum(abs.(reduce(hcat, ref.U)), dims=2)[:]
    e = es = er = ers = NaN; st = 0; ok = r.ret == "Success"
    if ok
        M = reduce(hcat, [wn(a, b, rt, at) for (a, b) in zip(U, ref.U)]); e, i = findmax(M); st = i[1]
        er = maximum(maximum(abs.(a .- b) ./ (at .+ rt .* rng)) for (a, b) in zip(U, ref.U))
        if ref.X !== nothing
            P = push!(copy(r.tcb.X), r.sol.u[end]); Q = push!(copy(ref.X), ref.Uend)
        else
            r2 = run1(name, con, m[4], rt, at; dense=true, maxiters)   # step ends of the same run
            k = 2:max(1, length(r2.sol.t) ÷ 2000):length(r2.sol.t)
            P = r2.sol.u[k]; Q = [hermite(ref.dense, t) for t in r2.sol.t[k]]
        end
        es = maximum(maximum(wn(a, b, rt, at)) for (a, b) in zip(P, Q))
        ers = maximum(maximum(abs.(a .- b) ./ (at .+ rt .* rng)) for (a, b) in zip(P, Q))
    end
    med = p90 = quiet = NaN
    if r.tcb !== nothing && ok
        d = sort(diff([0; r.tcb.acc .+ r.tcb.rej])); raw = diff([0; r.tcb.acc .+ r.tcb.rej])
        med = d[end÷2]; p90 = d[ceil(Int, 0.9end)]; quiet = sum(raw[end-end÷10:end]) / (length(raw) ÷ 10 + 1)
    end
    nfs = r.nr + (m[5] ? s.naccept - r.nticks : 0)
    @sprintf("%s,%d,%d,%s,%s,%d,%g,%g,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.4g,%d,%.4g,%.4g,%.4g,%g,%g,%.3g,%.3g", name, r.n, r.nticks, m[1], m[2], m[3], rt, at,
        r.ret, s.naccept, s.nreject, r.nr, nfs, r.nd, s.njacs, s.nw, s.nsolve, s.nnonliniter, s.nnonlinconvfail, e, st, es, er, ers, med, p90, quiet, r.wall)
end
if abspath(PROGRAM_FILE) == @__FILE__
    out = ARGS[1]; sre = Regex(get(ARGS, 2, ".")); mre = Regex(get(ARGS, 3, ".")); rts = length(ARGS) > 3 ? parse.(Float64, split(ARGS[4], ",")) : [1e-3,1e-6,1e-4]
    refs = Dict(n => deserialize("refs/$n.jls") for (n, _) in SCENARIOS if occursin(sre, n))
    jobs = [(n, m, r, a) for m in METHODS if occursin(mre, m[1]) for (n, _) in SCENARIOS if occursin(sre, n) for (r, a) in TOLS if r in rts]
    # one method per task, so each compiles once and in parallel with others
    q = Channel{Any}(length(METHODS)); foreach(m -> occursin(mre, m[1]) && put!(q, m), METHODS); close(q); L = ReentrantLock()
    open(out, "w") do io
        println(io, COLS)
        @sync for _ in 1:Threads.nthreads(); Threads.@spawn for m in q, (n, m2, r, a) in jobs
            m2[1] == m[1] || continue
            l = try; row(n, m, r, a, refs[n]); catch e; "$n,0,0,$(m[1]),$(m[2]),$(m[3]),$r,$a,ERR:" * replace(first(sprint(showerror, e), 120), r"[,\n]" => " ") * ","^19; end
            lock(L) do; println(io, l); flush(io); end
        end; end
    end
end
