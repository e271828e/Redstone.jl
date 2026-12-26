# Three rules for what `BS3`'s controller learns from a step the loop shortened. The localization
# is left out.
# It redefines parts of the loop in its own session. One long frame stands for no frame.
# From the repo's root: julia --project=test <this file>
include("models.jl")
const RULE = Ref(:today); const PERIOD = Ref(Inf); const PHASE = Ref(0.0); const REJ = Ref(0)
@eval Redstone function _decide!(stepper::RKStepper{BS3}, h::Float64, err::Float64)
    c = stepper.control; p = c.proposal; short = isfinite(p) && h < p * (1 - 1e-9)
    if !isfinite(err) || err > 1
        $REJ[] += 1
        shrink = isfinite(err) ? max(STEP_STRONGEST, STEP_SAFETY / cbrt(err)) : STEP_STRONGEST
        c.proposal = h * shrink
        p == Inf && (c.proposal = min(c.proposal, _starting_bound(stepper)))
        return false
    end
    rule = $RULE[]
    if short && rule === :ignore
        return true                                     # an accepted shortened step teaches nothing
    elseif short && rule === :scaled
        p / h > 10 && return true                       # too short to extrapolate from
        err *= (p / h)^3; h = p                         # the error the proposed length would have had
    end
    factor = c.memory == 0.0 ? STEP_SAFETY / cbrt(err) : STEP_SAFETY * err^-STEP_PI_ERROR * c.memory^STEP_PI_MEMORY
    c.proposal = h * clamp(factor, STEP_SHRINK, STEP_GROWTH)
    c.memory = max(err, STEP_MEMORY_FLOOR)
    true
end
const DIVIDE = Ref(false)
@eval Redstone function _frame_steps!(model::Model, k::Int, hooks::FrameHooks)
    exec, clock = model.exec, model.exec.clock
    model.floor_reported = false
    while true
        t = clock.t; n = floor((t - $PHASE[]) / $PERIOD[] + 1e-9) + 1
        stop = isfinite($PERIOD[]) ? n * $PERIOD[] + $PHASE[] : Inf
        limit = $DIVIDE[] ? stop : t + 1e6
        h = _shaped(model, propose(model.stepper), t, min(limit, t + 1e6))
        t + h > stop && (h = stop - t)
        h = integrate_step!(model, h, min(limit, t + 1e6), k)
        clock.t = abs(t + h - stop) < 1e-11 ? stop : t + h
        boundary!(model, OFF_TICK)
        settled!(hooks) && return true
        model.fresh = true
    end
end
rd(m) = state(m, "c").p
function go(rule, period; divide = false, phase = 0.0, kw...)
    RULE[] = rule; PERIOD[] = period; PHASE[] = phase; DIVIDE[] = divide; REJ[] = 0
    l = last(fly(osc, rd; stop = 60.0, algorithm = BS3(; kw...), h_min = 1//10^6, Δt_frame = 1000, h_max = 1, localization_budget = 1))
    l, REJ[]
end
for (label, divide, periods) in (("stops, cut", false, (Inf, 1.0, 0.3, 0.1)), ("due instants, equal division", true, (1.0, 0.3, 0.1)))
    println("== ", label)
    for period in periods, rule in (:today, :ignore, :scaled)
        l, r = go(rule, period; divide)
        fine = Dict(first(go(:today, period; divide, reltol = 1e-8, abstol = 1e-11)))
        err = isfinite(period) ? maximum(abs(v - fine[t]) for (t, v) in l if haskey(fine, t) && t > 0) : NaN
        println("every ", rpad(period, 5), rpad(rule, 8), " steps ", lpad(length(l) - 1, 5), "  rejected ", lpad(r, 4), "  evaluations ", 4 * (length(l) - 1 + r), "  max error ", round(err; sigdigits = 2))
    end
end
