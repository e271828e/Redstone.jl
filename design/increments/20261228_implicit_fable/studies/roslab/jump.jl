# Follow-up 2: a guard against jumps in a difference, on the edge cases and on the 20 models.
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

want = ("coulomb_cart_rest", "coulomb_cart_placed", "relay_rising", "relay_falling", "table_floor_falling", "table_round_rising", "robertson_small", "exp_small_fast")
let P = cases[findfirst(p -> p.name == "coulomb_cart_rest", cases)]
    ref = let r = M.solve(P, M.tab("Rodas5P"); rt=1e-10, at=1e-13); M.Ref(P, r.ts, r.xs, r.us) end
    println("cart at rest, velocity at the ticks 10 to 13, 40, 50, 60 (the command comes at tick 10), exact, then with differences")
    for (lab, r) in vcat([("exact", nothing)], [("$m $rt $j", M.solve(fwscale(P, rt, 1e-3rt), M.tab(m); rt, at=1e-3rt, jac=j)) for m in ("ROS34PW2", "Rodas5P") for rt in (1e-3, 1e-6) for j in (:fd, :fdjump)])
        v = [r === nothing ? ref(k*0.02)[1] : r.xs[searchsortedfirst(r.ts, k*0.02 - 1e-9)][1] for k in (10, 11, 12, 13, 40, 50, 60)]
        println("  ", rpad(lab, 24), join([@sprintf("%9.5f", a) for a in v], " "))
    end
end
crefs = Dict(n => (P = cases[findfirst(p -> p.name == n, cases)]; r = M.solve(P, M.tab("Rodas5P"); rt=1e-10, at=1e-13, maxatt=3_000_000, hmin=1e-18); (P, M.Ref(P, r.ts, r.xs, r.us))) for n in want)
@time Threads.@threads :greedy for (n, m, rt) in [(n, m, rt) for n in vcat(collect(want), [p.name for p in allprobs]) for m in FM for rt in (1e-3, 1e-6)]
    at = 1e-3rt; mine = haskey(crefs, n); P0, ref = mine ? crefs[n] : loadref(n); P = fwscale(P0, rt, at)
    for j in (:fd, :fdjump)
        r = M.solve(P, M.tab(m); rt, at, jac=j, maxatt=length(P.x0) > 20 ? 30_000 : 300_000, hmin=1e-18)
        emit(mine ? "2-jumpguard" : "2-jumpguard20", P, m, rt, at, string(j), r.st, r.st.status === :ok ? M.achieved(r, ref, rt, at) : Inf)
    end
end
