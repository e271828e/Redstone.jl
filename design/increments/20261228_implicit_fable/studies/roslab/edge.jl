# Follow-up 2: where a forward difference lies.
include("fcommon.jl")
val(x) = ForwardDiffValue(x)
import ForwardDiff
ForwardDiffValue(x) = x isa ForwardDiff.Dual ? ForwardDiff.value(x) : x
const δ1 = sqrt(eps())                      # the increment at a state of size 1
const TB1 = [0.2, 0.5, 0.1, 0.9, 0.4, 0.6, 0.3, 0.8, 0.5, 0.7, 0.2]
nsqrt(x) = x < 0 ? oftype(x, NaN) : sqrt(x)
volts(t) = t < 0.2 - 1e-9 ? 0.0 : t < 1.0 - 1e-9 ? 10.0 : -10.0
cases = M.Prob[
    # at rest with v = 0 exactly until a tick commands a motion
    M.Prob(name="coulomb_cart_rest", x0=zeros(2), u0=[0.0], period=0.02, tend=1.6, tick! = (u, x, t, k) -> (u[1] = volts(t)/5; nothing),
        f! = (dx, x, u, t) -> (dx[1] = u[1] - 0.5sign(x[1]); dx[2] = -1e4*(x[2] - x[1]); nothing)),
    M.Prob(name="coulomb_cart_placed", x0=[-0.5δ1*1e-3, 0.0], tend=1.0, f! = (dx, x, u, t) -> (dx[1] = 2 - 0.5sign(x[1]) - 0.1x[1]; dx[2] = -1e4*(x[2] - x[1]); nothing)),
    M.Prob(name="relay_rising", x0=[1 - δ1/2, 0.0, 0.0], tend=2.0, f! = (dx, x, u, t) -> (dx[1] = 0.2; dx[2] = -1e4*(x[2] - (x[1] > 1 ? 1.0 : 0.0)); dx[3] = x[2] - x[3]; nothing)),
    M.Prob(name="relay_falling", x0=[1 - δ1/2, 0.0, 0.0], tend=2.0, f! = (dx, x, u, t) -> (dx[1] = -0.2x[1]; dx[2] = -1e4*(x[2] - (x[1] > 1 ? 1.0 : 0.0)); dx[3] = x[2] - x[3]; nothing)),
    M.Prob(name="relay_still", x0=[1 - δ1/2, 0.0, 0.0], tend=2.0, f! = (dx, x, u, t) -> (dx[1] = zero(x[1]); dx[2] = -1e4*(x[2] - 0.3 - (x[1] > 1 ? 1.0 : 0.0)); dx[3] = x[2] - x[3]; nothing)),
    # x starts on the table's knot 0.3, and floor(0.3/0.1) is 2
    M.Prob(name="table_floor_falling", x0=[0.3, 0.1, 0.0], tend=2.0, f! = (dx, x, u, t) -> (dx[1] = -0.5x[2]*x[1]; dx[2] = 1e4*(TB1[clamp(floor(Int, val(x[1])/0.1) + 1, 1, 11)] - x[2]); dx[3] = x[2] - x[3]; nothing)),
    M.Prob(name="table_round_rising", x0=[0.25, 0.1, 0.0], tend=2.0, f! = (dx, x, u, t) -> (dx[1] = 0.3x[2]; dx[2] = 1e4*(TB1[clamp(round(Int, val(x[1])/0.1) + 1, 1, 11)] - x[2]); dx[3] = x[2] - x[3]; nothing)),
    # Robertson with its second species 1e7 times smaller, near 1e-12, and an exponential at its own scale of 1e-12
    M.Prob(name="robertson_small", x0=[1.0, 0, 0], tend=1e4, logsamples=true, f! = (dx, x, u, t) -> (a = 0.04x[1]; b = 1e4*(1e7x[2])*x[3]; c = 3e7*(1e7x[2])^2; dx[1] = b - a; dx[2] = (a - b - c)*1e-7; dx[3] = c; nothing)),
    M.Prob(name="exp_small_fast", x0=[0.0, 0.0], tend=10.0, f! = (dx, x, u, t) -> (y = x[1]*1e12; dx[1] = 1e-14*(2 + sin(t) - y*exp(y)); dx[2] = y - x[2]; nothing)),
    # the edge of a domain
    M.Prob(name="sqrt_empty_tank", x0=[0.0, 0.0], tend=10.0, f! = (dx, x, u, t) -> (dx[1] = x[2] - 0.5sqrt(x[1]); dx[2] = 1e4*(0.4 - x[2]) ; nothing)),
    M.Prob(name="sqrt_full_throws", x0=[1.0, 0.0], tend=5.0, f! = (dx, x, u, t) -> (dx[1] = 1e3*(0.5 + 0.3sqrt(1 - x[1]) - x[1]); dx[2] = x[1] - x[2]; nothing)),
    M.Prob(name="sqrt_full_nan", x0=[1.0, 0.0], tend=5.0, f! = (dx, x, u, t) -> (dx[1] = 1e3*(0.5 + 0.3nsqrt(1 - x[1]) - x[1]); dx[2] = x[1] - x[2]; nothing)),
    M.Prob(name="sqrt_full_slow", x0=[1.0, 0.0], tend=5.0, f! = (dx, x, u, t) -> (dx[1] = 0.3 - x[1] + 0.3sqrt(1 - x[1]); dx[2] = 1e4*(x[1] - x[2]); nothing)),
]
noisy(P, a) = (g! = P.f!; with(P; name=P.name*"_noise$a", f! = (dx, x, u, t) -> begin
    g!(dx, x, u, t); h = hash(map(val, x), hash(val(t)))
    for i in eachindex(dx); h = hash(i, h); dx[i] *= 1 + a*(2*(h % 0x100000)/0x100000 - 1); end; nothing end))
jobs = []
for P in cases
    ref = try
        r = M.solve(P, M.tab("Rodas5P"); rt=1e-10, at=1e-13, jac=startswith(P.name, "sqrt") ? :fdguard : :exact, maxatt=3_000_000, hmin=1e-18)
        r.st.status === :ok || error(string(r.st.status)); M.Ref(P, r.ts, r.xs, r.us)
    catch e; println(P.name, " reference: ", first(sprint(showerror, e), 100)); nothing end
    # `Ref` steps with the exact Jacobian, so the check below also covers it
    if ref !== nothing
        q = M.solve(P, M.tab("ROS34PW2"); rt=1e-8, at=1e-11, jac=startswith(P.name, "sqrt") ? :fdguard : :exact, maxatt=3_000_000, hmin=1e-18)
        println(rpad(P.name, 22), " reference checked with ROS34PW2 at 1e-8: ", q.st.status, " ", q.st.status === :ok ? @sprintf("%.1e of the 1e-6 tolerance", M.achieved(q, ref, 1e-6, 1e-9)) : "")
    end
    push!(jobs, (P, ref))
end
# the throwing case has the solution of the one that returns NaN
let at = findfirst(j -> j[1].name == "sqrt_full_throws", jobs), nan = findfirst(j -> j[1].name == "sqrt_full_nan", jobs)
    jobs[at] = (jobs[at][1], jobs[nan][2])
end
for (n, a) in Iterators.product(("servo", "H1_1e4_50Hz", "H2_1e4", "H3_1e4", "H5_1e4", "H4_n20", "vdp", "hires"), (1e-12, 1e-10, 1e-8))
    P, ref = loadref(n); push!(jobs, (noisy(P, a), ref))
end
@time Threads.@threads :greedy for (P0, ref, m, rt) in [(j..., m, rt) for j in jobs for m in FM for rt in (1e-3, 1e-6)]
    at = 1e-3rt; P = fwscale(P0, rt, at); hm = P.period > 0 ? P.period : 1.0
    for (v, kw) in ("ad" => (;), "fd" => (; jac=:fd), "fd_guard" => (; jac=:fdguard), "ad_floor" => (; hmax=hm, hfloor=hm/1e6, budget=7), "fd_floor" => (; jac=:fd, hmax=hm, hfloor=hm/1e6, budget=7))
        occursin("noise", P.name) && v in ("fd_guard", "ad_floor", "fd_floor") && continue
        s, e = try
            r = M.solve(P, M.tab(m); rt, at, maxatt=300_000, hmin=1e-18, kw...); r.st, r.st.status === :ok && ref !== nothing ? M.achieved(r, ref, rt, at) : Inf
        catch ex; M.Stats(status=Symbol(nameof(typeof(ex)))), Inf end
        emit("2-edge", P, m, rt, at, v, s, e)
    end
end
