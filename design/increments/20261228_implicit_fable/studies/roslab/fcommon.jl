include("common.jl")
const FHEAD = "part,problem,n,method,rtol,atol,variant,status,acc,rej,nf,njac,nfact,nsolve,attempts,floor_rej,floor_budget,err"
const FM = ["ROS34PW2", "Rodas4PW", "Rodas4P2", "Rodas5P"]
const FLOCK = ReentrantLock()
function emit(part, P, m, rt, at, v, s, err)
    lock(FLOCK) do
        new = !isfile("followup.csv"); open("followup.csv", "a") do io
            new && println(io, FHEAD)
            println(io, join((part, P.name, length(P.x0), m, rt, at, v, s.status, s.acc, s.rej, s.nf, s.njac, s.nfact, s.nsolve, s.attempts, s.floor_rej, s.floor_budget, @sprintf("%.4g", err)), ","))
        end
    end
end
with(P; kw...) = M.Prob(; (f => getfield(P, f) for f in fieldnames(M.Prob))..., kw...)
"The framework's least scale of a state."
fwscale(P, rt, at) = with(P; scale=fill(at/rt, length(P.x0)))
"The largest error at the ticks against `xs[k+1]`."
function tickerr(P, r, xs, rt, at)
    e = 0.0
    for k in 1:length(xs)-1
        i = searchsortedfirst(r.ts, P.t0 + k*P.period); i > length(r.ts) && return Inf
        r.ts[i] == P.t0 + k*P.period || error("no step end at tick $k")
        e = max(e, maximum(abs.(r.xs[i] .- xs[k+1]) ./ (at .+ rt .* abs.(xs[k+1]))))
    end
    e
end
