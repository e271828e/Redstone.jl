# Follow-up 3: the time derivative by one difference, with the clock starting at 0, 1e3 and 1.7e9 s.
include("fcommon.jl")
function shifted(P, T0)      # the model subtracts its epoch, so only the clock's resolution changes
    T0 == 0 && return P
    g!, k! = P.f!, P.tick!
    with(P; t0=T0, f! = (dx, x, u, t) -> g!(dx, x, u, t - T0), tick! = (u, x, t, k) -> k!(u, x, t - T0, k))
end
sq = sqrt(eps())
rules = ["exact" => (;), "zero" => (; ft=:zero),
    "sqrt_eps_t" => (; ft=(t, h) -> min(h, sqrt(eps(max(abs(t), h))))),       # the coordinator's
    "full_h" => (; ft=(t, h) -> h),
    "rel_t" => (; ft=(t, h) -> min(h, sq*max(abs(t), h))),
    "h_over_100" => (; ft=(t, h) -> min(h, max(h/100, 1024eps(t)))),          # a fraction of the step, held above the clock's resolution
    "geometric" => (; ft=(t, h) -> min(h, sqrt(h*eps(max(abs(t), h)))))]     # balances h·f_tt against the clock's resolution
names3 = ["prothero", "tracker", "servo_forced", "H1_1e3_50Hz", "H1_1e4_50Hz", "H1_1e4_400Hz", "H1_1e4_cont", "H4_n20"]
jobs = [(n, m, rt, T0, v, kw) for n in names3 for m in FM for rt in (1e-3, 1e-6) for T0 in (0.0, 1e3, 1.7e9) for (v, kw) in rules]
@time Threads.@threads :greedy for (n, m, rt, T0, v, kw) in jobs
    P0, ref = loadref(n); at = 1e-3rt; P = shifted(fwscale(P0, rt, at), T0)
    r = M.solve(P, M.tab(m); rt, at, jac=:fd, maxatt=150_000, kw...)
    emit("3-time", P, m, rt, at, "t0=$T0;$v", r.st, r.st.status === :ok ? M.achieved(r, ref, rt, at) : Inf)
end
