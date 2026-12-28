# Build and cache the references; check them with a second method.
include("rosenbrock.jl"); using .Ros, LinearAlgebra, Printf, Serialization
const M = Ros
include("problems.jl")
BLAS.set_num_threads(1)
Threads.@threads :dynamic for P in allprobs
    w = @elapsed r = M.solve(P, M.tab("Rodas5P"); rt=1e-11, at=1e-12, maxatt=5_000_000)
    q = M.solve(P, M.tab("Rodas4P"); rt=1e-10, at=1e-11, maxatt=5_000_000)
    ref = M.Ref(P, r.ts, r.xs, r.us)
    d = [M.achieved(q, ref, rt, at) for (rt, at) in ((1e-3, 1e-6), (1e-6, 1e-9))]
    amp = [maximum(abs(x[i]) for x in r.xs) for i in eachindex(P.x0)]
    serialize("refs/$(P.name).jls", (r.ts, r.xs, r.us, amp))
    @printf("%-14s n=%3d %s %s steps %7d  %6.1f s  Rodas4P against it: %.1e of 1e-3, %.1e of 1e-6\n", P.name, length(P.x0), r.st.status, q.st.status, length(r.ts)-1, w, d...); flush(stdout)
end
