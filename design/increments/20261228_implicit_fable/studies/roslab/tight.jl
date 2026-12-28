# Follow-up 1: exact Jacobian against forward differences, down to 1e-10.
include("fcommon.jl")
gridded(P) = P.period > 0 ? P : with(P; period=P.tend/200)
jobs = [(q, m, rt) for q in allprobs if length(q.x0) <= 20 && isfile("refs2/$(q.name).jls") for m in FM for rt in (1e-10, 1e-8, 1e-6, 1e-3)]
@time Threads.@threads :greedy for (q, m, rt) in jobs
    at = 1e-3rt; P = fwscale(gridded(q), rt, at); xs = deserialize("refs2/$(q.name).jls")
    # the second difference moves the increment by 1 %, which shows what is luck
    for (v, kw, PP) in (("exact", (;), P), ("fd", (; jac=:fd), P), ("fd_nudged", (; jac=:fd), with(P; scale=1.01P.scale)))
        r = M.solve(PP, M.tab(m); rt, at, maxatt=600_000, kw...)
        emit("1-tight", P, m, rt, at, v, r.st, r.st.status === :ok ? tickerr(P, r, xs, rt, at) : Inf)
    end
end
