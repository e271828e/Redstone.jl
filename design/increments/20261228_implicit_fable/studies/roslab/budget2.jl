# Follow-up 4, more variants: the floor and the attempt budget, at the default tolerance.
include("fcommon.jl")
H4 = ("H4_n100",)
jobs = []
for q in allprobs
    P0, ref = loadref(q.name); P = fwscale(P0, 1e-3, 1e-6)
    hs = P.period > 0 ? (("tick", P.period), ("1s", 1.0), ("10s", 10.0)) : (("1s", 1.0), ("10s", 10.0))
    for (hn, hm) in hs, m in vcat(FM, "ode23s"), (v, kw) in (
            "second.2" => (; hfloor=hm/1e6, budget=7, rej2=0.2), "second.1" => (; hfloor=hm/1e6, budget=7, rej2=0.1), "second.35" => (; hfloor=hm/1e6, budget=7, rej2=0.35), "second.2_budget10" => (; hfloor=hm/1e6, budget=10, rej2=0.2))
        push!(jobs, (P, ref, m, "hmax=$hn;$v", (; hmax=hm, jac=:fd, kw...)))
    end
end
@time Threads.@threads :greedy for (P, ref, m, v, kw) in jobs
    r = M.solve(P, M.tab(m); maxatt=300_000, kw...)
    emit("4-budget", P, m, 1e-3, 1e-6, v, r.st, r.st.status === :ok ? M.achieved(r, ref, 1e-3, 1e-6) : Inf)
end
