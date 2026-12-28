# Follow-up a: increment rules without a hand scale.
include("fcommon.jl")
src = read("edge.jl", String); include_string(Main, src[findfirst("import ForwardDiff", src)[1]:findfirst("jobs = []", src)[1]-1])
gridded(P) = P.period > 0 ? P : with(P; period=P.tend/200)
# a rigid body with every state at zero: rates, Euler angles, velocity, position, and three 1 ms actuators
body = M.Prob(name="body_at_zero", x0=zeros(15), u0=zeros(3), period=0.02, tend=3.0,
    tick! = (u, x, t, k) -> (u .= t < 0.1 - 1e-9 ? 0.0 : t < 1.0 - 1e-9 ? [0.5, -0.3, 0.2] : [-0.4, 0.3, -0.1]; nothing),
    f! = (dx, x, u, t) -> begin
        p, q, r, φ, θ, ψ, vx, vy, vz = x[1], x[2], x[3], x[4], x[5], x[6], x[7], x[8], x[9]
        dx[1] = -1.5q*r - 0.5p*abs(p) + x[13]; dx[2] = 0.8p*r - 0.5q*abs(q) + x[14]; dx[3] = -0.3p*q - 0.5r*abs(r) + x[15]
        dx[4] = p + (q*sin(φ) + r*cos(φ))*tan(θ); dx[5] = q*cos(φ) - r*sin(φ); dx[6] = (q*sin(φ) + r*cos(φ))/cos(θ)
        V = sqrt(vx^2 + vy^2 + vz^2 + 1e-12)
        dx[7] = -9.81sin(θ) - q*vz + r*vy - 0.05V*vx; dx[8] = 9.81sin(φ)*cos(θ) - r*vx + p*vz - 0.05V*vy; dx[9] = 9.81cos(φ)*cos(θ) - 9.81 - p*vy + q*vx - 0.05V*vz
        dx[10] = vx*cos(ψ) - vy*sin(ψ); dx[11] = vx*sin(ψ) + vy*cos(ψ); dx[12] = vz
        for i in 1:3; dx[12+i] = 1e3*(u[i] - x[12+i]); end; nothing end)
contact(off) = M.Prob(name="contact_offset", x0=[off + 0.02, 0.0, 0.0], tend=1.0, f! = (dx, x, u, t) -> begin
    pen = off - x[1]; N = pen > 0 ? 1e7*pen - 1e5*x[2] : zero(pen); dx[1] = x[2]; dx[2] = max(N, 0)/100 - 9.81; dx[3] = x[2] - x[3]; nothing end)
tightref(P) = (r = M.solve(P, M.tab("Rodas5P"); rt=1e-11, at=1e-13, maxatt=3_000_000, hmin=1e-18); r.st.status === :ok || error(P.name*string(r.st.status)); [r.xs[k == 0 ? 1 : searchsortedfirst(r.ts, k*P.period)] for k in 0:M.nticks(P)])
probs = Tuple{M.Prob,Any,Bool}[]
for q in allprobs
    length(q.x0) <= 20 ? push!(probs, (gridded(q), deserialize("refs2/$(q.name).jls"), true)) : push!(probs, (loadref(q.name)..., false))
end
push!(probs, (body, tightref(body), true))
push!(probs, (gridded(contact(1e6)), [x .+ [1e6, 0, 0] for x in tightref(gridded(contact(0.0)))], true))
push!(probs, (with(gridded(contact(0.0)); name="contact_zero"), tightref(gridded(contact(0.0))), true))
for n in ("robertson_small", "exp_small_fast", "coulomb_cart_rest", "sqrt_empty_tank")
    P = cases[findfirst(p -> p.name == n, cases)]
    P = n == "robertson_small" ? P : gridded(P); r = M.solve(P, M.tab("Rodas5P"); rt=1e-10, at=1e-13, jac=n == "sqrt_empty_tank" ? :fd : :exact, maxatt=3_000_000, hmin=1e-18)
    push!(probs, (P, M.Ref(P, r.ts, r.xs, r.us), false))
end
e0 = eps()
rules = ["exact" => nothing, "hairer" => x -> sqrt(e0*max(1e-5, abs(x))), "floor1e-3" => x -> sqrt(e0)*max(abs(x), 1e-3), "floor1" => x -> sqrt(e0)*max(abs(x), 1.0), "tied" => :tied]
pairs = [(1e-3, 1e-6), (1e-3, 1e-10), (1e-6, 1e-6), (1e-6, 1e-9), (1e-8, 1e-11), (1e-10, 1e-13)]
jobs = [(p, m, tol, r) for p in probs for m in FM for tol in pairs for r in rules if tol[1] >= 1e-6 || (p[3] && !(p[1].name in ("contact_offset", "contact_zero")))]
sort!(jobs; by = j -> -length(j[1][1].x0)); println(length(jobs), " runs")
@time Threads.@threads :greedy for ((P0, ref, grid), m, (rt, at), (v, rule)) in jobs
    P = rule === nothing ? P0 : with(P0; rule = rule === :tied ? (x -> sqrt(e0)*max(abs(x), at/rt)) : rule)
    s, e = try
        r = M.solve(P, M.tab(m); rt, at, jac=rule === nothing ? :exact : :fd, maxatt=rt < 1e-7 ? 250_000 : length(P.x0) > 20 ? 20_000 : 100_000, hmin=1e-18)
        r.st, r.st.status === :ok ? (grid ? tickerr(P, r, ref, rt, at) : M.achieved(r, ref, rt, at)) : Inf
    catch ex; M.Stats(status=Symbol(nameof(typeof(ex)))), Inf end
    emit("a-rules", P, m, rt, at, v, s, e)
end
