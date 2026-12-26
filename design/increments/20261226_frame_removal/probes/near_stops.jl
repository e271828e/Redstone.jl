# Stops that miss a tick by rounding: a step cut at every stop, against a stop taken as passed
# where a step's end lies within a few ulps of it. Ticks every 0.1 s, for 60 s, with one 1000 s
# frame for no frame. It redefines `_frame_steps!` and counts attempts in its own session.
# From the repo's root: julia --project=test <this file>
include("models.jl")
import Redstone: RK4
const STOPS = Ref(Float64[]); const SLACK = Ref(0.0); const TRIED = Ref(0)
@eval Redstone function _frame_steps!(model::Model, k::Int, hooks::FrameHooks)
    exec, deployment = model.exec, model.deployment
    clock, lattice, rows = exec.clock, deployment.lattice, deployment.schedule.rows
    near(t) = $SLACK[] * eps(max(abs(t), abs(_origin_clock(clock.t₀))))
    exec.has_localized && fill!(exec.events.loc_warned, false)
    model.floor_reported = false
    localizations = position = 0
    while position < lattice.frame
        (due, due_at) = _next_due(rows, lattice.base, position)
        target = min(lattice.frame, due_at)
        t_to = _instant(clock, target)
        steps = cld((target - position) * denominator(lattice.bound), numerator(lattice.bound))
        i = 1
        while clock.t != t_to
            t = clock.t
            stop = $STOPS[][searchsortedfirst($STOPS[], nextfloat(t + near(t)))]   # the first not passed
            proposal = propose(model.stepper)
            t_end = proposal === nothing ? _instant(clock, position, i, target - position, steps) :
                    t + _shaped(model, proposal, t, t_to)
            proposal === nothing || t_end - t != t_to - t || (t_end = t_to)
            cut = stop < t_end - near(t_end)
            cut && (t_end = stop)
            $TRIED[] += 1
            h = integrate_step!(model, t_end - t, t_to, k)
            h == t_end - t || (t_end = t + h; cut = false)      # a rejection took a shorter one
            clock.t = exec.has_localized ? _localize!(model, t, h, t_end, localizations) : t_end
            clock.t == t_end ? (cut || (i += 1)) : (localizations += 1)
            boundary!(model, due_at == target && clock.t == t_to ? due : OFF_TICK)
            settled!(hooks) && return true
            model.fresh = true
        end
        position = target
    end
    false
end
rd(m) = state(m, "c").p
added = let t = 0.0; [t += 0.1 for _ in 1:700] end
sets = ("none" => Float64[], "k/10" => [k / 10 for k in 1:700], "k * 0.1" => [k * 0.1 for k in 1:700], "t += 0.1" => added)
for (method, kw) in ("RK4" => (; algorithm = RK4(), h_max = 1//10), "BS3" => (; algorithm = BS3(), h_min = 1//10^6, h_max = 1)),
    (name, stops) in sets, slack in (0.0, 4.0)
    STOPS[] = [stops; Inf]; SLACK[] = slack; TRIED[] = 0
    log = last(fly(loop(1//10), rd; stop = 60.0, Δt_frame = 1000, localization_budget = 1000, localization_tol = 1e-9, kw...))
    ts = first.(log)
    println(method, "  stops ", rpad(name, 9), " slack ", slack, " ulps: steps ", lpad(length(log) - 1, 5), "  shorter than 1e-9 s ",
            lpad(count(<(1e-9), diff(ts)), 4), "  p at the end ", log[end][2])
end
