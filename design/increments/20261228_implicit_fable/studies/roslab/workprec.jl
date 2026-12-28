# Work against achieved error over a ladder of tolerances. The error is in units of (1e-3, 1e-6) throughout.
include("common.jl")
ms = ["ode23s", "ROS2S", "Rodas23W", "Rodas3P", "ROS34PW2", "ROS34PRw", "ROS3PRL2", "ROS34PW3", "Rodas4", "Rodas4P", "Rodas4P2", "Rodas4PW", "Rodas5P"]
io = open("workprec.csv", "w"); println(io, "problem,n,method,rtol,status,acc,rej,nf,njac,nsolve,err"); lk = ReentrantLock()
jobs = [(loadref(p.name)..., m, 10.0^-q) for p in allprobs if !(p.name in ("prothero", "H4_n50", "H4_n100")) for m in ms for q in 2:0.5:6]
@time Threads.@threads :greedy for (P, ref, m, rt) in jobs
    r = M.solve(P, M.tab(m); rt, at=1e-3rt, maxatt=100_000); s = r.st
    e = s.status === :ok ? M.achieved(r, ref, 1e-3, 1e-6) : Inf
    lock(lk) do; println(io, join((P.name, length(P.x0), m, rt, s.status, s.acc, s.rej, s.nf, s.njac, s.nsolve, e), ",")); end
end
close(io)
