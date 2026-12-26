# Stops under `BS3`, a step cut at the stop against equal division of the distance to it.
# It redefines `_frame_steps!` in its own session. One 1000 s frame stands for no frame.
# From the repo's root: julia --project=test <this file>
include("models.jl")
const MODE = Ref(:none); const PERIOD = Ref(1.0)
@eval Redstone function _frame_steps!(model::Model, k::Int, hooks::FrameHooks)
    exec, clock, lattice = model.exec, model.exec.clock, model.deployment.lattice
    t_to = oftype(clock.t, _instant(clock, lattice.frame)); t_unit = Inf; n = 0
    exec.has_localized && fill!(exec.events.loc_warned, false)
    model.floor_reported = false
    while clock.t < t_to
        t = clock.t
        stop = $MODE[] === :none ? Inf : (floor(t / $PERIOD[] + 1e-9) + 1) * $PERIOD[]
        limit = min(t_to, t_unit)
        p = propose(model.stepper)
        if $MODE[] === :shape
            limit = min(limit, stop); h = _shaped(model, p, t, limit)
        else
            h = _shaped(model, p, t, limit)
            t + h > stop && (h = stop - t)
        end
        h = integrate_step!(model, h, limit, k)
        t_end = abs(t + h - stop) < 1e-12 ? stop : h == limit - t ? limit : t + h
        clock.t = _localize!(model, t, h, t_end, n)
        star = clock.t != t_end
        star ? (n += 1; t_unit == Inf && (t_unit = t_end)) : (n = 0; t_unit = Inf)
        boundary!(model, OFF_TICK)
        settled!(hooks) && return true
        model.fresh = true
    end
    false
end
rd(m) = state(m, "c").p
go(mode, period; kw...) = (MODE[] = mode; PERIOD[] = period;
    last(fly(osc, rd; stop = 60.0, algorithm = BS3(; kw...), h_min = 1//10^6, Δt_frame = 1000, h_max = 1, localization_tol = 1e-9)))
MODE[] = :none
ref = go(:cut, 1.0; reltol = 1e-9, abstol = 1e-12); refat = Dict(ref)
base = go(:none, 1.0)
println("no stops: ", length(base) - 1, " steps, ends at ", base[end][1])
for period in (10.0, 1.0, 0.5), mode in (:cut, :shape)
    l = go(mode, period); ts = first.(l)
    hits = count(t -> t > 0 && isinteger(t / period), ts)
    same = something(findfirst(i -> l[i] != base[i], eachindex(l)), 0)
    err = maximum(abs(v - refat[t]) for (t, v) in l if t > 0 && isinteger(t))
    println("stop every ", rpad(period, 5), rpad(mode, 6), " steps ", length(l) - 1, "  stops hit ", hits,
            "  first step that differs at t = ", round(base[same][1]; digits = 4), "  max error at stops ", round(err; sigdigits = 2))
end
