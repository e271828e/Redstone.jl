# Follow-up 6: the Jacobian kept across a rejection against one per attempt.
include("fcommon.jl")
for q in allprobs, rt in (1e-3, 1e-6)
    P0, ref = loadref(q.name); at = 1e-3rt; P = fwscale(P0, rt, at)
    for (v, k) in (("kept", true), ("per_attempt", false))
        r = M.solve(P, M.tab("Rodas5P"); rt, at, jac=:fd, keepJ=k); emit("6-keep", P, "Rodas5P", rt, at, v, r.st, M.achieved(r, ref, rt, at))
    end
end
