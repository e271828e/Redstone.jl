# The alternative that the user rejected on 2026-12-27. It overrides the loop as it stood at 9d74259b,
# and runs on that commit alone.
# Run it from the root of the tree: TREE=$PWD JULIA_LOAD_PATH="@:@stdlib" julia --startup-file=no --project=test <this file>
# The alternative: an adaptive substep is cut only once the whole attempt was accepted.
include(joinpath(@__DIR__, "bits.jl"))
rig() = Group((; f = TransferFunction(num = (1.0,), den = (0.02, 0.01, 1.0))); input_wires = ("in" => "f/u",))
dep = Deployment(rig(); h_max = 1, h_min = 1//10^6, algorithm = BS3())
function lost_moved()
    live = Simulation(dep); init!(live, set(u = (in = 1.0,))); step!(live; steps = 3); stage!(live, "in" => -5.0); step!(live; steps = 3); trc = trace(live); lost = 0
    for k in 1:400
        own = trc.last_boundary * k / 401
        a = Simulation(dep); replay!(a, trc); run!(a; t_end = own); n = length(trace(a).batches)
        replay!(a, trc; from = checkpoint(a)); run!(a); n += length(trace(a).batches); n == 1 || (lost += 1)
    end
    bounds(land) = (s = Simulation(dep); init!(s, set(u = (in = 1.0,)); land_at = land); step!(s; t_until = 6.0); status_series(s).t)
    ref = bounds(()); moved = 0; hit = 0
    for k in 1:1000
        T = 5.0 * k / 1000 + 0.00012345; b = bounds(T); moved += filter(<(T), b) != filter(<(T), ref); hit += T in b
    end
    many = bounds(0.1:0.1:6)
    println("batches lost ", lost, " of 400; boundaries moved before the instant ", moved, " of 1000, landed ", hit, "; boundaries with an instant every 0.1 s ", length(many), " for ", length(ref))
end
print("shipped:     "); lost_moved()
@eval Redstone begin
    @inline function _shaped(model::Model, proposal::Float64, t, t_limit, land_at::Float64)
        isnan(proposal) && _refuse_nan_proposal(model, proposal, t)
        remaining = t_limit - t
        steps = _shaped_steps(model, proposal, t, t_limit)
        h = steps == 1 ? remaining : isinf(steps) ? oftype(remaining, _clamped(model, proposal)) : remaining / steps
        h, steps == 1 ? t_limit : t + h
    end
    @inline function integrate_substep!(model::Model, h, t_end, t_limit, land_at::Float64)
        exec = model.exec; cursor, clock = exec.cursor, exec.clock; t = clock.t; attempt = 0
        while true
            attempt += 1; _phase!(cursor, :integrate); cursor.attempt = attempt
            carried = checkpoint_stepper(model.stepper)
            accepted = attempt!(model.stepper, model, h)
            accepted || (_at_floor(model, h, t, t_limit) && (accepted = _report_floor!(model, t, h, attempt, :rejected)))
            if accepted
                clock.t = t
                if propose(model.stepper) !== nothing && _crosses(clock, t_end, land_at)
                    copyto!(exec.xbuf, first(start_point(model.stepper))); restore_stepper!(model.stepper, carried)
                    t_end = oftype(t_end, land_at); h = t_end - t; attempt -= 1; continue
                end
                clock.t = t + h; xnext = end_point(model.stepper); _check_finite!(model, xnext); copyto!(exec.xbuf, xnext); return h, t_end
            end
            copyto!(exec.xbuf, first(start_point(model.stepper))); clock.t = t
            if attempt == model.deployment.attempt_budget
                (h, t_end) = _shaped(model, Float64(model.deployment.h_min), t, t_limit, land_at); _report_floor!(model, t, h, attempt, :budget)
            else
                (h, t_end) = _shaped(model, propose(model.stepper), t, t_limit, land_at)
            end
        end
    end
end
print("alternative: "); lost_moved()
