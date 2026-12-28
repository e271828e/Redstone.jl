# The tick in isolation: attempts per tick against kick size over tolerance and wf*Ts. usage: kick.jl out.csv
include("survey.jl")
const KM = filter(m -> m[1] in ("BS3","DP5","ROCK2","Rosenbrock23","ROS3P","Rodas3","Rodas3P","ROS3PRL2","ROS34PW2_J1","ROS34PRw_J1","Rodas4","Rodas4P","Rodas5P","TRBDF2","Kvaerno3","KenCarp3","KenCarp4","Kvaerno5","TRBDF2_N","KenCarp4_N","RadauIIA5","QNDF","FBDF"), METHODS)
q = Channel{Any}(100); foreach(m -> put!(q, m), KM); close(q); L = ReentrantLock()
open(ARGS[1], "w") do io
    println(io, "method,family,order,reltol,wfTs,K_over_tol,acc_per_tick,rej_per_tick,nf_per_tick,njac_per_tick,nW_per_tick,nsolve_per_tick,err_rng_tick,ret")
    @sync for _ in 1:Threads.nthreads(); Threads.@spawn for m in q, wT in (1.0, 3.0, 10.0, 30.0, 100.0, 1e3, 1e4), kt in (0.0, 0.1, 1.0, 10.0, 100.0, 1000.0), (rt, at) in ((1e-3, 1e-6), (1e-6, 1e-9))
        rt == 1e-6 && kt == 1000.0 && continue      # K = 1e-3 there; kept below by the 1e3..1e5 rows
        K = kt * rt; con = () -> KICKPROBE(; wf = wT / 0.01, Ts = 0.01, K, nticks = 100)
        r = run1("K", con, m[4], rt, at); nt = 100
        ref = run1("K", con, Rodas5P(autodiff=AD), 1e-11, 1e-13; maxiters=10^7)
        e = maximum(maximum(abs.(a .- b)) for (a, b) in zip(r.tcb.X, ref.tcb.X)) / rt
        s = r.s; nf = r.nr + (m[5] ? s.naccept - nt : 0)
        lock(L) do; @printf(io, "%s,%s,%d,%g,%g,%g,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.3g,%s\n", m[1], m[2], m[3], rt, wT, kt, s.naccept/nt, s.nreject/nt, nf/nt, s.njacs/nt, s.nw/nt, s.nsolve/nt, e, r.ret); flush(io); end
    end; end
end
