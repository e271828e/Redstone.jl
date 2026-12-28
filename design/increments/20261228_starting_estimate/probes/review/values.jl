# My own statement of the rule, against `start!`, over many states, scales, tolerances and orders.
include("head.jl")
import Redstone: _start_stepper!, start!, propose
function mine(f, x, t, reltol, abstol, order, reach, limit)
    k1 = collect(f(t, x)); x = collect(x)
    rate = maximum(isnan(k) ? NaN : abs(k) / max(abs(xi), abstol / reltol) for (k, xi) in zip(k1, x))
    any(isnan, k1) && (rate = NaN)
    isfinite(rate) || return 0.0
    p = min(rate == 0 ? Inf : 0.01 / rate, reach)
    k2 = collect(f(t + p, SVector{length(x)}(x .+ p .* k1)))
    s = [max(abs(a), abs(b - a) / p) / (abstol + reltol * abs(xi)) for (a, b, xi) in zip(k1, k2, x)]
    if any(!isfinite, s)
        return min(rate == 0 ? Inf : 0.8 * reltol^(1/order) / rate, limit)
    end
    m = maximum(s)
    min(rate == 0 ? Inf : 1 / rate, m == 0 ? Inf : (0.01 / m)^(1/order), limit)
end
rng = Xoshiro(7); worst = 0.0; n = 0; seen_kinds = Dict{Symbol,Int}()
for trial in 1:60
    N = rand(rng, 1:4)
    x0 = SVector{N}(rand(rng, (0.0, 1.0, -1.0), N) .* exp10.(rand(rng, N) .* 24 .- 12))
    A = SMatrix{N,N}(randn(rng, N, N) .* exp10.(rand(rng, N, N) .* 8 .- 4)); b = SVector{N}(randn(rng, N))
    kind = rand(rng, (:lin, :quad, :rest, :nan2, :inf2, :nan1, :huge))
    seen_kinds[kind] = get(seen_kinds, kind, 0) + 1
    f = kind === :lin ? ((t, x) -> A * x + b * cos(t)) : kind === :quad ? ((t, x) -> A * (x .* x) .- b * t) :
        kind === :rest ? ((t, x) -> zero(x) * t) : kind === :nan2 ? ((t, x) -> t > 2 ? x * NaN : A * x) :
        kind === :inf2 ? ((t, x) -> t > 2 ? x .+ Inf : A * x) : kind === :nan1 ? ((t, x) -> x * NaN) :
        ((t, x) -> A * x .* 1e300 .+ 1e300)
    reltol, abstol = exp10(-rand(rng, 1:8)), exp10(-rand(rng, 1:12))
    for (alg, order) in ((BS3(; reltol, abstol), 3), (DP5(; reltol, abstol), 5))
        model = Model(Group((; c = Vec(f, x0))); h_max = 1000, algorithm = alg)
        for reach in (1e-9, 1e-3), limit in (1e-6, 1e3)
            init!(model; t0 = 2)
            start!(model.stepper, model, reach, limit)
            got, want = propose(model.stepper), mine(f, x0, 2.0, reltol, abstol, order, reach, limit)
            gap = got == want ? 0.0 : abs(got - want) / abs(want)
            global n += 1; global worst = max(worst, gap)
            (gap < 1e-12) || println((kind, N, reltol, abstol, order, reach, limit, got, want))
            isfinite(got) && got ≥ 0 || println("BAD VALUE ", (kind, got))
        end
    end
end
println("compared $n, worst relative gap $worst, seen_kinds $seen_kinds")
