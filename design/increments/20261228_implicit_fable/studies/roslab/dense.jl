# Question 6: interpolants over accepted steps, the step after a tick first, then event times.
include("common.jl")
import .StiffModels as S
const KICK = adapt("kickprobe", () -> S.KICKPROBE(wf=1e4, Ts=0.01, K=0.1, nticks=50); fast=[2])
const KICK5 = adapt("kickprobe_1e5", () -> S.KICKPROBE(wf=1e5, Ts=0.01, K=0.1, nticks=50); fast=[2])

"""
A second-order dense output for a 4-stage W method with R(inf) = 0, from its own stages:
`Σb = θ`, `Σbα = θ²/2`, `Σbγ = 0`, and a value at infinity of `(1-θ)²`. The four conditions fix it.
"""
function derived(T)
    s = M.nstages(T); Γ = inv(LowerTriangular(Matrix(Diagonal(fill(1/T.γ, s)) - T.C))); α = T.A*Γ; B = α + Γ
    a, g = vec(sum(α, dims=2)), vec(sum(Γ, dims=2)); rinf = B \ ones(s)
    K = [ones(s)'; a'; g'; rinf']; Γi = inv(Matrix(Γ))
    θ -> Γi' * (K \ [θ, θ^2/2, 0.0, 1 - (1-θ)^2])
end
dense_of(T) = T.dense !== nothing ? T.dense : T.name in ("ROS34PW2", "ROS34PRw") ? derived(T) : nothing
for n in ("ROS34PW2", "ROS34PRw"); d = derived(M.tab(n)); println(n, " derived dense closes on b: ", maximum(abs, d(1.0) - M.tab(n).b)); end

hermite(r, f1, θ) = @. (1-θ)*r.x0 + θ*r.x1 + θ*(θ-1)*((1-2θ)*(r.x1-r.x0) + (θ-1)*r.h*r.f0 + θ*r.h*f1)
quad(r, f1, θ) = @. r.x1 + (θ-1)*r.h*f1 + (θ-1)^2*(r.x0 - r.x1 + r.h*f1)
own(d, r, θ) = (w = d(θ); x = copy(r.x0); for i in eachindex(w); w[i] == 0 || (x .+= w[i] .* r.U[i]); end; x)
const GRID = vcat(0.0, exp10.(range(-4, -1, 25)), 0.12:0.02:1.0)
"The local truth over the step, from its own start, on the grid."
function truth(P, r)
    x = r.x0; out = [x]
    for i in 2:length(GRID); x = M.step_to(P, r.t + GRID[i-1]*r.h, x, r.u, (GRID[i]-GRID[i-1])*r.h, 4); push!(out, x); end
    out
end
f1of(P, r) = (d = similar(r.x1); P.f!(d, r.x1, r.u, r.t + r.h); d)
q(v, p) = isempty(v) ? NaN : quantile(v, p)

probs = [("kickprobe", KICK), ("kickprobe_1e5", KICK5), [(n, theprob(n)) for n in ("servo", "satloop", "H1_1e4_50Hz", "H2_1e4", "H5_1e4", "modes")]...]
csv = open("dense.csv", "w")
println(csv, "problem,method,rtol,ticks,rej_after_tick,lambda_h_median,lambda_h_max,interp,overshoot_med,overshoot_max,frac_over10,over_tol_med,over_tol_max,err_tol_med,err_tol_max,other_err_med,other_err_max,end_err_med,end_err_max")
for (name, P) in probs, (rt, at) in TOLS, T in M.METHODS
    r = M.solve(P, T; rt, at, record=true); r.st.status === :ok || continue
    J = zeros(length(P.x0), length(P.x0)); fi = P.fast
    firsts = filter(z -> z.first, r.recs); others = filter(z -> !z.first, r.recs)
    length(firsts) > 60 && (firsts = firsts[1:end÷60:end]); length(others) > 100 && (others = others[1:end÷100:end])
    lh = [(M.jac_exact!(J, P, z.x0, z.u, z.t); maximum(abs(J[i,i]) for i in fi)*z.h) for z in firsts]
    d = dense_of(T); kinds = d === nothing ? ("hermite", "quad") : ("hermite", "quad", "own")
    acc = Dict(k => (Float64[], Float64[], Float64[], Float64[]) for k in kinds); enderr = Float64[]
    for (set, z) in vcat([(1, z) for z in firsts], [(2, z) for z in others])
        tr = truth(P, z); f1 = f1of(P, z)
        sc = [at + rt*max(abs(z.x0[i]), abs(z.x1[i])) for i in eachindex(z.x0)]
        set == 1 && push!(enderr, maximum(abs.(z.x1 - tr[end]) ./ sc))
        for k in kinds
            y = [k == "hermite" ? hermite(z, f1, θ) : k == "quad" ? quad(z, f1, θ) : own(d, z, θ) for θ in GRID]
            e = maximum(maximum(abs.(y[m] - tr[m]) ./ sc) for m in eachindex(GRID))
            if set == 1
                push!(acc[k][2], e)
                over = 0.0; ot = 0.0
                for i in fi
                    lo, hi = extrema(v[i] for v in tr); ylo, yhi = extrema(v[i] for v in y)
                    ot = max(ot, (yhi - hi)/sc[i], (lo - ylo)/sc[i])
                    hi - lo > 2*sc[i] || continue        # a visible kick only
                    over = max(over, (yhi - hi)/(hi-lo), (lo - ylo)/(hi-lo))
                end
                push!(acc[k][1], over); push!(acc[k][4], ot)
            else push!(acc[k][3], e) end
        end
    end
    for k in kinds
        a = acc[k]
        println(csv, join((name, T.name, rt, M.nticks(P), r.st.rejtick, round(q(lh, .5), sigdigits=3), round(maximum(lh), sigdigits=3), k,
            [round(v, sigdigits=3) for v in (q(a[1], .5), maximum(a[1]), count(>(0.1), a[1])/length(a[1]), q(a[4], .5), maximum(a[4]), q(a[2], .5), maximum(a[2]), q(a[3], .5), isempty(a[3]) ? NaN : maximum(a[3]), q(enderr, .5), maximum(enderr))]...), ","))
    end
end
close(csv)

# events
bis(g, a, b) = (ga = g(a); for _ in 1:80; m = (a+b)/2; (g(m) > 0) == (ga > 0) ? (a = m) : (b = m); end; (a+b)/2)
events = [("H3_1e4", "touchdown zu=0", x -> x[3], 0.0), ("H3_1e4", "wheel rate 100", x -> x[5] - 100, 0.0), ("H3_1e4", "rebound vu=0 after 0.1 s", x -> x[4], 0.1),
          ("servo", "current 20 A after the tick at 0.2", x -> x[3] - 20, 0.2), ("servo", "current 5 A", x -> x[3] - 5, 0.2), ("servo", "angle 0.5", x -> x[1] - 0.5, 0.2),
          ("H2_1e4", "current 1 A", x -> x[1] - 1, 0.02), ("H5_1e4", "current 0.7", x -> x[6] - 0.7, 0.5), ("vdp", "x1=0", x -> x[1], 0.0)]
io = open("events.csv", "w"); println(io, "problem,event,method,rtol,t_ref,h,interp,dt_global,dt_local,fake_crossings")
for (name, label, g, t0) in events
    P, ref = loadref(name)
    i = findfirst(i -> ref.ts[i] >= t0 && (g(ref.xs[i]) > 0) != (g(ref.xs[i+1]) > 0), 1:length(ref.ts)-1)
    tr = bis(t -> g(ref(t)), ref.ts[i], prevfloat(ref.ts[i+1]))
    for (rt, at) in TOLS, T in M.METHODS
        r = M.solve(P, T; rt, at, record=true); r.st.status === :ok || continue
        j = findfirst(z -> z.t >= t0 - 1e-12 && (g(z.x0) > 0) != (g(z.x1) > 0), r.recs); j === nothing && continue
        z = r.recs[j]; f1 = f1of(P, z)
        tl = bis(θ -> g(θ == 0 ? z.x0 : M.step_to(P, z.t, z.x0, z.u, θ*z.h, 30)), 0.0, 1.0)
        d = dense_of(T); kinds = d === nothing ? ("hermite", "quad") : ("hermite", "quad", "own")
        for k in kinds
            Y(z, f1, θ) = k == "hermite" ? hermite(z, f1, θ) : k == "quad" ? quad(z, f1, θ) : own(d, z, θ)
            θe = bis(θ -> g(Y(z, f1, θ)), 0.0, 1.0)
            # a crossing the interpolant shows inside a step whose ends and truth agree on the sign
            fake = 0
            for w in r.recs[max(1, end÷2000):max(1, length(r.recs)÷2000):end]
                (g(w.x0) > 0) == (g(w.x1) > 0) || continue; fw = f1of(P, w)
                m = findfirst(θ -> (g(Y(w, fw, θ)) > 0) != (g(w.x0) > 0), 0.05:0.05:0.95); m === nothing && continue
                (g(M.step_to(P, w.t, w.x0, w.u, 0.05m*w.h, 60)) > 0) == (g(w.x0) > 0) && (fake += 1)
            end
            println(io, join((name, label, T.name, rt, tr, @sprintf("%.3g", z.h), k, @sprintf("%.2e", z.t + θe*z.h - tr), @sprintf("%.2e", (θe - tl)*z.h), fake), ","))
        end
    end
end
close(io)
