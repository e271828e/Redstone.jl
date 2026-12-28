include(joinpath(@__DIR__, "rosenbrock.jl")); using .Ros, LinearAlgebra, Printf, Serialization, Statistics
const M = Ros
include("problems.jl")
BLAS.set_num_threads(1)
"The cached reference, and the problem with its difference scales set to the states' amplitudes."
function loadref(name)
    P = theprob(name); ts, xs, us, amp = deserialize(joinpath(@__DIR__, "refs", "$name.jls"))
    P = M.Prob(; (f => getfield(P, f) for f in fieldnames(M.Prob))..., scale=max.(amp, 1e-9))
    P, M.Ref(P, ts, xs, us)
end
const TOLS = ((1e-3, 1e-6), (1e-6, 1e-9))
const HEAD = "problem,n,method,rtol,variant,status,acc,rej,nf,njac,nfact,nsolve,attempts,hsame,hsame_bits,rej_after_tick,err"
row(P, T, rt, v, s, err) = join((P.name, length(P.x0), T.name, rt, v, s.status, s.acc, s.rej, s.nf, s.njac, s.nfact, s.nsolve, s.attempts, s.hsame, s.hsame_bits, s.rejtick, @sprintf("%.4g", err)), ",")
function runone(P, ref, T, rt, at; kw...)
    cap = length(P.x0) < 20 ? 100_000 : 30_000
    r = M.solve(P, T; rt, at, maxatt=cap, kw...)
    r.st, r.st.status === :ok ? M.achieved(r, ref, rt, at) : Inf
end
