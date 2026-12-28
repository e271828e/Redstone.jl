# Follow-up 4: the floor and the attempt budget, at the default tolerance.
include("fcommon.jl")
H4 = ("H4_n100",)
jobs = []
for q in allprobs
    P0, ref = loadref(q.name); P = fwscale(P0, 1e-3, 1e-6)
    hs = P.period > 0 ? (("tick", P.period), ("1s", 1.0), ("10s", 10.0)) : (("1s", 1.0), ("10s", 10.0))
    for (hn, hm) in hs, m in vcat(FM, "ode23s"), (v, kw) in (
            "free" => (;), "default" => (; hfloor=hm/1e6, budget=7), "floor1e9" => (; hfloor=hm/1e9, budget=7), "budget10" => (; hfloor=hm/1e6, budget=10), "budget12" => (; hfloor=hm/1e6, budget=12),
            "shrink.1" => (; hfloor=hm/1e6, budget=7, rfloor=0.1), "shrink.05" => (; hfloor=hm/1e6, budget=7, rfloor=0.05), "floor1e9_budget12" => (; hfloor=hm/1e9, budget=12), "floor1e9_shrink.1" => (; hfloor=hm/1e9, budget=7, rfloor=0.1),
            "onreject" => (; hfloor=hm/1e6, budget=7, tickstart=:onreject), "floor1e9_onreject" => (; hfloor=hm/1e9, budget=7, tickstart=:onreject))
        push!(jobs, (P, ref, m, "hmax=$hn;$v", (; hmax=hm, jac=:fd, kw...)))
    end
end
@time Threads.@threads :greedy for (P, ref, m, v, kw) in jobs
    r = M.solve(P, M.tab(m); maxatt=300_000, kw...)
    emit("4-budget", P, m, 1e-3, 1e-6, v, r.st, r.st.status === :ok ? M.achieved(r, ref, 1e-3, 1e-6) : Inf)
end
