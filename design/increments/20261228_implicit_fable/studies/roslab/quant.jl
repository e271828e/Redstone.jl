# Follow-ups c and d: quantized maps, and a forcing with a jump exactly at a tick.
include("fcommon.jl")
import ForwardDiff
const FDu = ForwardDiff
q32(x::FDu.Dual{T}) where {T} = FDu.Dual{T}(q32(FDu.value(x)), FDu.partials(x)); q32(x::Float64) = Float64(Float32(x))
nn(x, h) = h*round(FDu.value(x)/h)                    # the nearest knot; its derivative is zero
step5(u, x, t, k) = (u[1] = isodd(k ÷ 5) ? 0.9 : 0.4; nothing)
# z is fast and holds the map, or feeds it to the slow x; `Q` maps a state to the table's value
curve(z) = z + 0.08z^2
stiffpath(name, Q) = M.Prob(; name, x0=[0.3, 0.3], u0=[0.4], period=0.02, tend=1.0, tick! = step5, f! = (dx, x, u, t) -> (dx[1] = x[2] - x[1]; dx[2] = 1e4*(u[1] - Q(x[2])); nothing))
softpath(name, Q) = M.Prob(; name, x0=[0.3, 0.3], u0=[0.4], period=0.02, tend=1.0, tick! = step5, f! = (dx, x, u, t) -> (dx[1] = 3*(x[2] - Q(x[1])); dx[2] = 1e4*(u[1] - curve(x[2])); nothing))
smooth(f) = f("smooth", curve)
cases = Any[(stiffpath("float32_stiff", z -> curve(q32(z))), smooth(stiffpath)), (softpath("float32_soft", z -> curve(q32(z))), smooth(softpath)),
    # the result is rounded too, as in a table held in Float32
    (stiffpath("float32_out_stiff", z -> q32(curve(z))), smooth(stiffpath)), (softpath("float32_out_soft", z -> q32(curve(z))), smooth(softpath)),
    # a gain looked up at the nearest knot
    (P -> (P, P))(stiffpath("nearest_stiff", z -> z*(1 + 0.08nn(z, 0.1)))), (P -> (P, P))(softpath("nearest_soft", z -> z*(1 + 0.08nn(z, 0.1))))]
jobs = []
for (P, R) in cases
    r = M.solve(R, M.tab("Rodas5P"); rt=1e-10, at=1e-13, maxatt=3_000_000, hmin=1e-18); println(P.name, " reference ", r.st.status, " ", r.st.attempts)
    push!(jobs, (P, M.Ref(R, r.ts, r.xs, r.us)))
end
@time Threads.@threads :greedy for ((P0, ref), m, rt) in [(j, m, rt) for j in jobs for m in FM for rt in (1e-3, 1e-6)]
    at = 1e-3rt; e0 = eps()
    for (v, jac, rule) in (("ad", :exact, nothing), ("fd_floor1e-3", :fd, x -> sqrt(e0)*max(abs(x), 1e-3)), ("fd_floor1", :fd, x -> sqrt(e0)*max(abs(x), 1.0)), ("fd_hairer", :fd, x -> sqrt(e0*max(1e-5, abs(x)))),
                           ("fd_1e-5", :fd, x -> 1e-5*max(abs(x), 1e-3)), ("fdjump", :fdjump, x -> sqrt(e0)*max(abs(x), 1e-3)))
        P = with(P0; rule); r = M.solve(P, M.tab(m); rt, at, jac, maxatt=100_000, hmin=1e-18)
        emit("c-quant", P, m, rt, at, v, r.st, r.st.status === :ok ? M.achieved(r, ref, rt, at) : Inf)
    end
end
# d: z tracks a step written in time; the step at 1 s falls on a tick
sq = sqrt(eps())
frules = ["exact" => :exact, "zero" => :zero, "sqrt_eps_t" => (t, h) -> min(h, sqrt(eps(max(abs(t), h)))), "full_h" => (t, h) -> h, "geometric" => (t, h) -> min(h, sqrt(h*eps(max(abs(t), h))))]
for (lab, before) in (("t<=1", t -> t <= 1), ("t<1", t -> t < 1)), T0 in (0.0, 1000.0), stiff in (true, false)
    g(t) = before(t - T0) ? 0.0 : 1.0
    P = M.Prob(name="step_in_time_$(lab)_$(stiff ? "stiff" : "soft")_$T0", t0=T0, x0=[0.0, 0.0], u0=[0.0], period=0.1, tend=2.0,
        f! = stiff ? ((dx, x, u, t) -> (dx[1] = x[2] - x[1]; dx[2] = -1e4*(x[2] - g(t)); nothing)) : ((dx, x, u, t) -> (dx[1] = 3g(t) - x[1]; dx[2] = -1e4*(x[2] - x[1]); nothing)))
    R = with(P; name="r", t0=0.0, tick! = (u, x, t, k) -> (u[1] = k >= 10 ? 1.0 : 0.0; nothing),
        f! = stiff ? ((dx, x, u, t) -> (dx[1] = x[2] - x[1]; dx[2] = -1e4*(x[2] - u[1]); nothing)) : ((dx, x, u, t) -> (dx[1] = 3u[1] - x[1]; dx[2] = -1e4*(x[2] - x[1]); nothing)))
    q = M.solve(R, M.tab("Rodas5P"); rt=1e-10, at=1e-13, hmin=1e-18); ref = M.Ref(R, q.ts, q.xs, q.us)
    for m in FM, rt in (1e-3, 1e-6), (v, ft) in frules
        at = 1e-3rt; r = M.solve(fwscale(P, rt, at), M.tab(m); rt, at, jac=:fd, ft, maxatt=100_000, hmin=1e-18)
        s = M.solve(fwscale(P, rt, at), M.tab(m); rt, at, jac=:fd, ft, maxatt=100_000, hmin=1e-18, hmax=0.1, hfloor=1e-7, budget=7)
        emit("d-jump", P, m, rt, at, v, r.st, r.st.status === :ok ? M.achieved(r, ref, rt, at) : Inf)
        emit("d-jump", P, m, rt, at, v*"_floor", s.st, s.st.status === :ok ? M.achieved(s, ref, rt, at) : Inf)
    end
end
