# Follow-up e: a parameter sensitivity carried by Dual states, with the Jacobian over the values alone.
include("fcommon.jl")
import ForwardDiff
const F = ForwardDiff
struct P1 end                                                    # the tag of the carried partial
D(v, p) = F.Dual{P1}(v, p); vl(x) = F.value(P1, x); pt(x) = F.partials(P1, x, 1)
F.:≺(::Type{P1}, ::Type{<:F.Tag}) = false; F.:≺(::Type{<:F.Tag}, ::Type{P1}) = true      # the carried partial is the outermost
# each model takes its parameter; ticks work on Duals
models = [
    ("vdp_mu", p -> ((dx, x, u, t) -> (dx[1] = x[2]; dx[2] = p*(1 - x[1]^2)*x[2] - x[1]; nothing)), 1000.0, [2.0, 0.0], 500.0, 0.0, (u, x, t, k) -> nothing, 0),
    ("robertson_k1", p -> ((dx, x, u, t) -> (a = p*x[1]; b = 1e4*x[2]*x[3]; c = 3e7*x[2]^2; dx[1] = b - a; dx[2] = a - b - c; dx[3] = c; nothing)), 0.04, [1.0, 0, 0], 100.0, 0.0, (u, x, t, k) -> nothing, 0),
    ("tracker_cubic", p -> ((dx, x, u, t) -> (dx[1] = -x[1] - x[1]*x[2] + 0.8; dx[2] = -1e4*(x[2] + p*x[2]^3 - x[1]^2*sin(3t)); nothing)), 0.2, [1.0, 0.0], 10.0, 0.0, (u, x, t, k) -> nothing, 0),
    ("servo_friction", p -> ((dx, x, u, t) -> (dx[1] = x[2]; dx[2] = (0.1x[3] - 0.02x[2] - p*tanh(x[2]/0.05))/0.01; dx[3] = (u[1] - 0.5x[3] - 0.1x[2])/1e-4; nothing)), 0.02, zeros(3), 2.0, 0.02,
        (u, x, t, k) -> (r = t < 0.2 ? 0.0 : t < 1.0 ? 1.0 : -0.5; u[1] = clamp(20*(r - x[1]) - 1.5x[2], -24, 24); nothing), 1),
    ("valve_sqrt", p -> ((dx, x, u, t) -> (dx[1] = 1e4*(x[3]*sqrt(1 - x[1] + 0.01x[1]^2) - x[1] - x[2]); dx[2] = p*x[1] - 20x[2] - 2x[2]^3; dx[3] = 150*(u[1] - x[3]); nothing)), 100.0, zeros(3), 1.0, 0.02,
        (u, x, t, k) -> (u[1] = isodd(k ÷ 10) ? 0.2 : 0.8; nothing), 1)]
"The augmented system of the values and the partials, for the reference."
function augmented(name, f, p0, x0, tend, per, tick, nu)
    n = length(x0); one(T, v, s) = F.Dual{P1}(v, s)
    M.Prob(; name, x0=vcat(x0, zeros(n)), u0=zeros(2nu), tend, period=per,
        tick! = (u, x, t, k) -> (nu == 0 && return nothing; ud = [D(u[i], u[nu+i]) for i in 1:nu]; tick(ud, [D(x[i], x[n+i]) for i in 1:n], t, k); u[1:nu] = vl.(ud); u[nu+1:2nu] = pt.(ud); nothing),
        f! = (dx, x, u, t) -> (y = [D(x[i], x[n+i]) for i in 1:n]; d = Vector{F.Dual{P1,promote_type(eltype(x), typeof(t)),1}}(undef, n);
            f(D(p0, 1.0))(d, y, [D(u[i], u[nu+i]) for i in 1:nu], t); for i in 1:n; dx[i] = vl(d[i]); dx[n+i] = pt(d[i]); end; nothing))
end
"""
Integrate the Dual state. `full` adds the Jacobian's own derivative, `dU = W⁻¹(dr + dJ U)`; without it the
Jacobian is a constant to the partials. The steps are those of the values alone.
"""
function dualrun(f, p0, x0, tend, per, tick, nu, T, rt, at; full=false)
    n = length(x0); pd = f(D(p0, 1.0)); pv = f(p0); s = M.nstages(T)
    u = [D(0.0, 0.0) for _ in 1:nu]; x = [D(v, 0.0) for v in x0]
    P = M.Prob(; name="v", f! = pv, x0, u0=zeros(nu), tend, period=per, tick! = tick)
    r = M.solve(P, T; rt, at, record=true); r.st.status === :ok || return nothing
    ts = [0.0]; xs = [copy(x)]; k = 0; worst = 0.0
    for z in r.recs
        z.first && nu > 0 && (tick(u, x, k*per, k); k += 1)
        J = F.jacobian(y -> (d = similar(y); pv(d, y, vl.(u), z.t); d), vl.(x)); lu_ = lu(I/(z.h*T.γ) - J)
        Jd = full ? F.jacobian(v -> (d = Vector{F.Dual{P1,eltype(v),1}}(undef, n); pd(d, D.(v, pt.(x)), u, z.t); pt.(d)), vl.(x)) : nothing     # the partial of J
        dt = F.derivative(τ -> (d = Vector{F.Dual{P1,typeof(τ),1}}(undef, n); pd(d, x, u, τ); vcat(vl.(d), pt.(d))), z.t); dT = D.(dt[1:n], dt[n+1:2n])
        U = Vector{Vector{eltype(x)}}(undef, s); fs = similar(U)
        for i in 1:s
            if i > 1 && T.same[i] != 0; fs[i] = fs[T.same[i]]
            else; y = copy(x); for j in 1:i-1; y .+= T.A[i,j] .* U[j]; end; fs[i] = similar(x); pd(fs[i], y, u, z.t + T.c[i]*z.h); end
            b = fs[i] .+ z.h*T.d[i] .* dT; for j in 1:i-1; b = b .+ (T.C[i,j]/z.h) .* U[j]; end
            v = lu_ \ vl.(b); q = pt.(b); full && (q = q .+ Jd * v); U[i] = D.(v, lu_ \ q)
        end
        x = x .+ sum(T.b[i] .* U[i] for i in 1:s)
        worst = max(worst, maximum(abs.(vl.(x) .- z.x1)))
        push!(ts, z.t + z.h); push!(xs, copy(x))
    end
    (; ts, xs, r.st, worst)
end
println("max over 200 instants | at the end. value error in tolerances; partial error in units of rtol*|partial|, |partial| no less than 1e-3 of its peak. `J const`: the Jacobian over the values; `J full`: its derivative too")
for (name, f, p0, x0, tend, per, tick, nu) in models
    A = augmented(name, f, p0, x0, tend, per, tick, nu); n = length(x0)
    a = M.solve(A, M.tab("Rodas5P"); rt=1e-10, at=1e-13, maxatt=3_000_000, hmin=1e-18); a.st.status === :ok || (println(name, " reference ", a.st.status); continue)
    ref = M.Ref(A, a.ts, a.xs, a.us); b = M.solve(A, M.tab("Rodas4P"); rt=1e-9, at=1e-12, maxatt=3_000_000, hmin=1e-18)
    peak = [maximum(abs(x[n+i]) for x in a.xs) for i in 1:n]
    chk = maximum(abs(b.xs[end][n+i] - a.xs[end][n+i]) / (1e-6*max(abs(a.xs[end][n+i]), 1e-3peak[i])) for i in 1:n if peak[i] > 0)
    # central differences of two tight runs of the values
    dp = 1e-4p0; w(p) = M.solve(M.Prob(; name, f! = f(p), x0, u0=zeros(nu), tend, period=per, tick! = tick), M.tab("Rodas5P"); rt=1e-11, at=1e-13, maxatt=3_000_000, hmin=1e-18).xs[end]
    cd = (w(p0+dp) .- w(p0-dp)) ./ 2dp; cdm = maximum(abs(cd[i] - a.xs[end][n+i]) / max(abs(a.xs[end][n+i]), 1e-3peak[i]) for i in 1:n if peak[i] > 0)
    @printf("%s: reference against Rodas4P %.1e of the 1e-6 unit, against central differences %.1e relative\n", name, chk, cdm)
    for m in FM, (rt, at) in TOLS
        out = String[]
        for full in (false, true)
            r = dualrun(f, p0, x0, tend, per, tick, nu, M.tab(m), rt, at; full); r === nothing && (push!(out, "failed"); continue)
            ev = es = 0.0; last = 0; ee = 0.0
            for s in vcat(M.samples(A), tend)
                i = min(searchsortedfirst(r.ts, s*(1 - 1e-12)), length(r.ts)); i == last && s != tend && continue; last = i; y = ref(r.ts[i])
                e = maximum(abs(pt(r.xs[i][j]) - y[n+j]) / (rt*max(abs(y[n+j]), 1e-3peak[j])) for j in 1:n if peak[j] > 0)
                ev = max(ev, maximum(abs(vl(r.xs[i][j]) - y[j]) / (at + rt*abs(y[j])) for j in 1:n)); es = max(es, e); s == tend && (ee = e)
            end
            push!(out, @sprintf("%8.3g | %8.3g", es, ee))
            full || (global steps = r.st.acc; global valerr = ev)
            emit("e-dual", A, m, rt, at, full ? "Jfull" : "Jconst", r.st, es); emit("e-dual", A, m, rt, at, full ? "Jfull_end" : "Jconst_end", r.st, ee)
        end
        @printf("   %-9s %.0e  steps %6d  values %8.3g   J const %s   J full %s\n", m, rt, steps, valerr, out...)
    end
end
