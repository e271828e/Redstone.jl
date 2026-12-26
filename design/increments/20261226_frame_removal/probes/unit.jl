# The loop unit with and without a fixed end, under `BS3` with the localization budget lifted.
# It redefines `_frame_steps!` in its own session, copied from `src/frame.jl` at `eb613bd7`.
# From the repo's root: julia --project=test <this file>
include("models.jl")
# Session-only override of the frame loop: LIMIT[] caps the steps after a t* at the end of the step it cut.
const LIMIT = Ref(false)
const KIND = Vector{Tuple{Float64,Bool}}()      # (clock, is it a t*)
@eval Redstone function _frame_steps!(model::Model, k::Int, hooks::FrameHooks)
    exec, deployment = model.exec, model.deployment
    clock, lattice, rows = exec.clock, deployment.lattice, deployment.schedule.rows
    origin = (k - 1) * lattice.frame
    exec.has_localized && fill!(exec.events.loc_warned, false)
    model.floor_reported = false
    localizations = 0; position = 0
    while position < lattice.frame
        (due, due_at) = _next_due(rows, lattice.base, origin + position)
        target = min(lattice.frame, due_at - origin)
        is_due = target == due_at - origin
        t_to = oftype(clock.t, _instant(clock, origin + target))
        t_unit = t_to; opened = false
        while clock.t != t_to
            t = clock.t
            h = integrate_step!(model, _shaped(model, propose(model.stepper), t, t_unit), t_unit, k)
            t_end = h == t_unit - t ? t_unit : t + h
            clock.t = _localize!(model, t, h, t_end, localizations)
            star = clock.t != t_end
            star && (localizations += 1)
            boundary!(model, is_due && clock.t == t_to ? due : OFF_TICK)
            push!($KIND, (clock.t, star))
            if $LIMIT[]
                # the unit's end is fixed by the step that opened it, and a quiet step closes the unit
                star ? (opened || (t_unit = t_end; opened = true)) : (t_unit = t_to; opened = false)
                star || (localizations = 0)
            end
            settled!(hooks) && return true
            model.fresh = true
        end
        position = target
    end
    false
end
function summarize(name, make; stop, read = m -> 0, budget = 10^6, h_max = 1)
    for lim in (false, true)
        LIMIT[] = lim; empty!(KIND)
        m, l = fly(make, read; stop, algorithm = BS3(), h_min = 1//100000, Δt_frame = 1000, h_max,
                   localization_budget = budget, localization_tol = 1e-9)
        quiet = [0.0; [t for (t, s) in KIND if !s]; KIND[end][1]]
        run = best = 0
        for (_, s) in KIND; run = s ? run + 1 : 0; best = max(best, run); end
        println(rpad(name, 26), lim ? "bounded unit  " : "unit as stated", "  steps ", lpad(length(KIND), 5), "  t* ", lpad(count(last, KIND), 4),
                "  most t* in a unit ", lpad(best, 4), "  longest unit ", round(maximum(diff(quiet)); digits = 3), " s")
    end
end
for w in (0.3, 0.05, 0.01); summarize("relay every $(2w) s", () -> Relay(w); stop = 10.0); end
summarize("oscillator, rare events", osc; stop = 60.0)
