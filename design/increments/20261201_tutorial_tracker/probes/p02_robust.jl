# K11's robustness on the built model at the chapter's rates: the 50 m step with K base ticks of
# added command delay before the actuators, and with the tracker at the INS's multiplier, under
# design B (the worktree's default) and the old weights. The permuted linearization's difference.
include(joinpath(@__DIR__, "common.jl")); include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))
import Redstone.Library: Delay

const old_qx = map(e -> 1 / e^2, (V = 5.0, γ = 0.05, θ = 0.05, q = 0.2, h = 20.0))

function with_command_delay(model, n_ticks)
    children = merge(model.children, (delay_δe = Delay(K = n_ticks, v0 = solution.δe), delay_δt = Delay(K = n_ticks, v0 = solution.δt)))
    wires = map(local_wires(model)) do wire
        wire == ("selection/δe" => "actuators/δe_cmd") ? ("delay_δe/y" => "actuators/δe_cmd") :
        wire == ("selection/δt" => "actuators/δt_cmd") ? ("delay_δt/y" => "actuators/δt_cmd") : wire
    end
    Group(model; children, local_wires = (wires..., "selection/δe" => "delay_δe/u", "selection/δt" => "delay_δt/u"))
end
tracker_at(model, multiplier) =
    Group(model; children = merge(model.children, (tracker = Group(model.children.tracker; sample_times = (lqr = Relative(multiplier),)),)))

function base_model(weights)
    model = flight_modes(solution, linearization)
    weights === :new && return model
    Group(model; children = merge(model.children, (tracker = probe_tracker(linearization; gains = lqr_gains(linearization; qx = old_qx)),)))
end

function figures(sim)
    times = logged_times(sim)
    h, V = logged_signal(sim, "plant", :h), logged_signal(sim, "plant", :V)
    lim = logged_signal(sim, "actuators/δe_limiter", "")
    act = logged_face(sim, "actuators", :δe)
    late = times .>= 75
    last_off = findlast(x -> abs(x - 1050) > 1, h)
    w = window(sim, 90, 120)
    (peak = maximum(h), settle = last_off === nothing ? 0.0 : times[last_off] - 5, late_h = maximum(abs, h[late] .- 1050),
     late_V = maximum(abs, V[late] .- 50), swing = maximum(lim[w]) - minimum(lim[w]), act_swing = maximum(act[w]) - minimum(act[w]),
     act_jump = largest_jump(act, sim, 90, 120))
end
show_figures(label, f) = @printf("%-34s peak %.4f settle %7.3f late h %.4f V %.4f | limiter swing %.4f actuator swing %.4f jump %.2e\n",
                                 label, f.peak, f.settle, f.late_h, f.late_V, f.swing, f.act_swing, f.act_jump)

println("rate check: imu ", sensor_multipliers.imu, " ins ", sensor_multipliers.ins)
for weights in (:new, :old)
    model = base_model(weights)
    show_figures("$weights plain", figures(fly(model, step_writes(); start = TRACKER)))
    for n_ticks in (weights === :new ? (4, 8, 12, 16) : (1, 2, 4))
        show_figures("$weights delay $(5n_ticks) ms", figures(fly(with_command_delay(model, n_ticks), step_writes(); start = TRACKER)))
    end
    show_figures("$weights tracker at INS", figures(fly(tracker_at(model, sensor_multipliers.ins), step_writes(); start = TRACKER)))
    flush(stdout)
end
# The tracker at the INS's multiplier: the schedule's divisor.
rows = Simulation(tracker_at(flight_modes(solution, linearization), sensor_multipliers.ins); loop_deployment...).model.deployment.schedule.rows
println("tracker/lqr divisor at INS: ", only(row.D for row in rows if row.path == "tracker/lqr"))
rows = Simulation(with_command_delay(flight_modes(solution, linearization), 4); loop_deployment...).model.deployment.schedule.rows
println("delay divisors: ", [(row.path, row.D) for row in rows if startswith(row.path, "delay")])

# The permuted tap set's gains.
aircraft = Simulation(Longitudinal(); Δt_frame = 1//100)
trim!(aircraft, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5)))
permuted = linearize(aircraft, taps(x = (h = get_state("", :h), q = get_state("", :q), θ = get_state("", :θ),
                                         γ = get_state("", :γ), V = get_state("", :V)),
                                    u = (δt = get_input_face(:δt), δe = get_input_face(:δe)),
                                    y = (V = get_output("", :V), h = get_output("", :h))))
gains, moved = lqr_gains(linearization), lqr_gains(permuted)
@printf("permuted: K_fbk %.2e K_fwd %.2e K_int %.2e\n", maximum(abs, Matrix(moved.K_fbk) .- Matrix(gains.K_fbk)[[2, 1], [5, 4, 3, 2, 1]]),
        maximum(abs, Matrix(moved.K_fwd) .- Matrix(gains.K_fwd)[[2, 1], [2, 1]]),
        maximum(abs, Matrix(moved.K_int) .- Matrix(gains.K_int)[[2, 1], [2, 1]]))
println("keyword order free: ", lqr_gains(linearization; qx = map(e -> 1 / e^2, (h = 20.0, q = 0.5, θ = 0.1, γ = 0.1, V = 5.0))) == gains)
