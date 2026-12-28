# Reference solutions: Rodas5P at 1e-11/1e-13, cross-checked by RadauIIA5 at 1e-11/1e-13.
include("common.jl")
names_ = isempty(ARGS) ? first.(SCENARIOS) : ARGS
q = Channel{Any}(1000); for (n, c) in SCENARIOS; n in names_ && put!(q, (n, c)); end; close(q)
L = ReentrantLock()
@sync for _ in 1:Threads.nthreads(); Threads.@spawn for (name, con) in q
    try
    ts = con()[4]; ticked = con()[5] !== nothing
    sm = samples(name, ts)
    go(alg, r, a) = run1(name, con, alg, r, a; maxiters=50_000_000)
    r1 = go(Rodas5P(autodiff=AD), 1e-11, 1e-13); r2 = go(RadauIIA5(autodiff=AD), 1e-11, 1e-13)
    U1, U2 = r1.sol.u, r2.sol.u
    w(u, v, rt, at) = maximum(abs.(u .- v) ./ (at .+ rt .* abs.(v)))
    d = maximum(w(a, b, 1e-6, 1e-9) for (a, b) in zip(U1, U2))
    dt = ticked ? maximum(w(a, b, 1e-6, 1e-9) for (a, b) in zip(r1.tcb.X, r2.tcb.X)) : NaN
    # dense reference for the step-end error where there are no ticks
    ds = ticked ? nothing : (s = run1(name, con, Rodas5P(autodiff=AD), 1e-11, 1e-13; dense=true, maxiters=50_000_000).sol; s)
    lock(L) do
        serialize("refs/$name.jls", (; t=sm, U=U1[1:200], Uend=U1[end], X=ticked ? r1.tcb.X : nothing, dense=ds === nothing ? nothing : (t=ds.t, u=ds.u)))
        @printf "%-14s len %d/%d Rodas5P %s acc %d  Radau %s acc %d  cross-diff in units of (1e-6,1e-9): samples %.3g ticks %.3g  wall %.0f %.0f\n" name length(U1) length(U2) r1.ret r1.s.naccept r2.ret r2.s.naccept d dt r1.wall r2.wall
        flush(stdout)
    end
    catch e; lock(L) do; println(name, " FAILED ", first(sprint(showerror, e), 400)); flush(stdout); end; end
end; end
