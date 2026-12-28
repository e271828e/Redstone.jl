include("common.jl")
const R = (:bounded, :simple, :sliver)
mk = ARGS[1] == "BS3" ? BS3 : DP5
probs = ("osc1" => Osc(1.0), "osc5" => Osc(5.0), "vdp1" => VdP(1.0), "vdp5" => VdP(5.0))
t_end = 21.0
gm(v) = exp(sum(log, v) / length(v))
rows = NamedTuple[]
for (name, p) in probs[parse.(Int, split(ARGS[2], ","))], per in (1//20, 1//8, 3//10, 7//10, 1//1)
    spans = Float64(t_end / per); root() = rig(p; tick = per)
    ref = fly(:now, root(), DP5(reltol = 1e-12, abstol = 1e-13); h_max = 2, t_end)
    # the tick instants alone, the same in every run
    at = [k for k in 1:floor(Int, t_end / per)]; inst = [Float64(k * per) for k in at]
    pos = Dict(zip(ref.t, ref.x)); inst = filter(t -> haskey(pos, t), inst)
    function cell(rule, tol)
        f = fly(rule, root(), mk(reltol = tol, abstol = tol / 1000); h_max = 2, t_end)
        d = Dict(zip(f.t, f.x))
        (a = f.acc + f.rej, rej = f.rej, e = sqrt(sum(sum(abs2, d[t] .- pos[t]) for t in inst) / length(inst)))
    end
    tols = [10.0^q for q in -2:-0.5:-8.5]
    now = [cell(:now, tol) for tol in tols]
    # today's curve, its error made monotone
    es = log.([c.e for c in now]); as = log.([c.a for c in now]); o = sortperm(es); es = es[o]; as = as[o]
    at_error(e) = (l = log(e); (l < es[1] || l > es[end]) ? NaN : (i = clamp(searchsortedlast(es, l), 1, length(es) - 1);
        w = es[i+1] == es[i] ? 0.0 : (l - es[i]) / (es[i+1] - es[i]); exp(as[i] + w * (as[i+1] - as[i]))))
    for (i, tol) in enumerate(tols)
        1e-7 * 0.99 < tol < 1.01e-3 || continue
        for r in R
            c = cell(r, tol)
            push!(rows, (; name, per, tol, r, raw = c.a / now[i].a, eq = c.a / at_error(c.e), aps = now[i].a / spans, de = c.e / now[i].e))
        end
    end
end
for x in rows; println(join((mk, x.name, x.per, x.tol, x.r, x.raw, x.eq, x.aps, x.de), ",")); end
