# Fixed-step RK4: largest stable step, and largest step that meets each tolerance. h divides the tick.
include("survey.jl")
function rk4(name, con, k, ref)            # k steps per tick, or k steps in all when there are no ticks
    f!, x0, p, ts, tk = con(); x = copy(x0); n = length(x); k1, k2, k3, k4, y = (zeros(n) for _ in 1:5)
    seg = tk === nothing ? [ts...] : [0.0; ticktimes(tk.period, ts); ts[2]]
    X = Vector{Float64}[]; m = 0
    for s in 1:length(seg)-1
        tk === nothing || tk.tick!(p, x, seg[s]); h = (seg[s+1] - seg[s]) / k; t = seg[s]
        for i in 1:k
            t = seg[s] + (i - 1) * h
            f!(k1, x, p, t); @. y = x + h / 2 * k1; f!(k2, y, p, t + h / 2); @. y = x + h / 2 * k2
            f!(k3, y, p, t + h / 2); @. y = x + h * k3; f!(k4, y, p, t + h)
            @. x = x + h / 6 * (k1 + 2k2 + 2k3 + k4); m += 1
            tk === nothing && (i % max(1, k ÷ 200) == 0) && push!(X, [t + h; x])
            (maximum(abs, x) < 1e6) || return Inf, Inf, m
        end
        tk === nothing || push!(X, copy(x))
    end
    R = reduce(hcat, ref.U); rng = maximum(abs.(R), dims=2)[:]
    ws(u, v, rt, at) = maximum(abs.(u .- v) ./ (at .+ rt .* rng))
    Q = tk === nothing ? [hermite(ref.dense, z[1]) for z in X] : push!(copy(ref.X), ref.Uend)
    P = tk === nothing ? [z[2:end] for z in X] : X
    e(rt, at) = maximum(ws(a, b, rt, at) for (a, b) in zip(P, Q))
    e(1e-3, 1e-6), e(1e-6, 1e-9), m
end
"Smallest k with ok(k), by doubling and bisection."
function least(ok, kmax)
    hi = 1; while !ok(hi); hi *= 2; hi > kmax && return -1; end
    lo = hi ÷ 2; while hi - lo > max(1, hi ÷ 200); mid = (lo + hi) ÷ 2; ok(mid) ? (hi = mid) : (lo = mid); end; hi
end
open("rk4.csv", "w") do io
    println(io, "scenario,criterion,steps_per_tick_or_run,h,steps,nf,err_rng_step_1e-3,err_rng_step_1e-6")
    for (name, con) in SCENARIOS
        ref = deserialize("refs/$name.jls"); ts = con()[4]; tk = con()[5]; T = tk === nothing ? ts[2] : tk.period
        kmax = tk === nothing ? 2^23 : 2^13
        for (crit, ok) in (("stable", k -> rk4(name, con, k, ref)[1] < 100), ("tol1e-3", k -> rk4(name, con, k, ref)[1] <= 1), ("tol1e-6", k -> rk4(name, con, k, ref)[2] <= 1))
            k = least(ok, kmax); k < 0 && (println(io, "$name,$crit,-1,,,,,"); continue)
            e3, e6, m = rk4(name, con, k, ref)
            @printf(io, "%s,%s,%d,%.4g,%d,%d,%.3g,%.3g\n", name, crit, k, T / k, m, 4m, e3, e6); flush(io)
        end
    end
end
