# The probes' flights and figures over chapter 9's model or a variant.

# Fly `model` from the trim with the mode `start` from the outset (the latch publishes it at its
# first tick after t0, 0.1 s), staging each `(t, face => value)` of `writes` while stopped at its
# nominal time, then run to `t_end`.
function fly(model, writes; start = MANUAL, t_end = 120.0, noise = true)
    sim = Simulation(model; loop_deployment...)
    init!(sim, override(manual(solution), set(u = (mode = start,))))
    frame = 0
    for (t, write) in sort(collect(writes); by = first)
        step!(sim; frames = frame_index(t) - frame)
        frame = frame_index(t)
        stage!(sim, write)
    end
    run!(sim; t_end)
    sim
end

step_writes(; h_step = 50.0, t_step = 5.0) = Any[(t_step, "h_ref" => 1000.0 + h_step)]
pull_writes() = Any[(5.0, "δe_pilot" => solution.δe - 0.02), (7.0, "δe_pilot" => solution.δe)]

# The step's figures: peak, last time off by 1 m, late errors after 75 s, airspeed excursion, the
# elevator command's steady jitter over [90, 100).
function step_figures(sim; t_step = 5.0)
    times = logged_times(sim)
    h, V = logged_signal(sim, "plant", :h), logged_signal(sim, "plant", :V)
    late = times .>= 75
    δe = logged_face(sim, "selection", :δe)
    last_off = findlast(x -> abs(x - 1050) > 1, h)
    (peak = maximum(h), settle_1m = last_off === nothing ? 0.0 : times[last_off] - t_step,
     late_h = maximum(abs, h[late] .- 1050), late_V = maximum(abs, V[late] .- 50),
     V_exc = maximum(abs, V .- 50), jitter = largest_jump(δe, sim, 90, 100),
     δe_std = std(δe[window(sim, 90, 120)]))
end

# The handover's figures, at the snapshot where the latched mode first reads `dest` after `t`:
# the selected commands' jumps there, the largest change behind each actuator over the next
# 0.1 s, each standby controller's gap to the selected command just before, and its largest
# gap over [t - 5, t), and the selected elevator's steady jitter over [t - 5, t).
function handover_figures(sim, t, dest)
    times = logged_times(sim)
    latched = logged_signal(sim, "selection/latch", "")
    k = findfirst(i -> times[i] > t && latched[i] == dest, eachindex(times))
    sel = (δe = logged_face(sim, "selection", :δe), δt = logged_face(sim, "selection", :δt))
    act = (δe = logged_face(sim, "actuators", :δe), δt = logged_face(sim, "actuators", :δt))
    ctrl = (cascade = (δe = logged_face(sim, "cascade", :δe), δt = logged_face(sim, "cascade", :δt)),
            tracker = (δe = logged_face(sim, "tracker", :δe), δt = logged_face(sim, "tracker", :δt)))
    t_sw = times[k]
    gaps = Dict{String, Float64}()
    for (name, c) in pairs(ctrl), axis in (:δe, :δt)
        gaps["$(name)_$(axis)_at"] = abs(c[axis][k - 1] - sel[axis][k - 1])
        gaps["$(name)_$(axis)_max"] = largest_gap(c[axis], sel[axis], sim, t - 5, t)
    end
    (t_sw = t_sw, jump_δe = abs(sel.δe[k] - sel.δe[k - 1]), jump_δt = abs(sel.δt[k] - sel.δt[k - 1]),
     act_δe = largest_jump(act.δe, sim, t_sw - 0.001, t_sw + 0.1), act_δt = largest_jump(act.δt, sim, t_sw - 0.001, t_sw + 0.1),
     act_δe_before = largest_jump(act.δe, sim, t - 5, t), act_δt_before = largest_jump(act.δt, sim, t - 5, t),
     jitter_δe = largest_jump(sel.δe, sim, t - 5, t), jitter_δt = largest_jump(sel.δt, sim, t - 5, t), gaps)
end
