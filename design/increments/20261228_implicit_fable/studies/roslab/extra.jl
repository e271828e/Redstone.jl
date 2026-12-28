# Follow-ups: the difference increment's floor, and a Jacobian refreshed at every tick and on a rejection.
include("common.jl")
rescale(P, s) = M.Prob(; (f => getfield(P, f) for f in fieldnames(M.Prob))..., scale=fill(s, length(P.x0)))
jobs = []
for Q in allprobs
    P, ref = loadref(Q.name)
    for m in ("ode23s", "Rodas23W", "Rodas3P", "ROS34PW2", "ROS34PRw", "ROS3PRL2", "Rodas4P", "Rodas4P2", "Rodas4PW", "Rodas5P"), (rt, at) in TOLS
        for s in (1.0, 1e-3, 1e-6); push!(jobs, (rescale(P, s), ref, M.tab(m), rt, at, "fd_scale$s", (; jac=:fd))); end
        P.period > 0 && push!(jobs, (P, ref, M.tab(m), rt, at, "pertick", (; age=typemax(Int), jactick=true)))
    end
end
sort!(jobs; by = j -> -length(j[1].x0))
io = open("extra.csv", "w"); println(io, HEAD); lk = ReentrantLock()
@time Threads.@threads :greedy for (P, ref, T, rt, at, v, kw) in jobs
    s, e = runone(P, ref, T, rt, at; kw...)
    lock(lk) do; println(io, row(P, T, rt, v, s, e)); end
end
close(io)
