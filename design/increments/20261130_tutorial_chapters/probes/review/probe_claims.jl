# Probes for the cold review of tutorial increment 3. Run from the review worktree:
#   julia --startup-file=no --project=docs ../tutorial_3_review_probes/probe_claims.jl
import Redstone: Simulation, trim!, set, init!, run!, step!, stage!, lifecycle, series, reads, get_output,
    get_input_face, at, combine, linearize, labeled, taps, get_state, termination
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, pitch_hold, autopilot, cruise, piloted,
    hand_flown, approach
import ComponentArrays
using LinearAlgebra

solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution

# 1. The lifecycle after step!, after run! to t_end.
let sim = Simulation(Longitudinal(); Δt_frame = 1//100)
    init!(sim, set(x = (θ = solution.θ,), u = (δe = solution.δe, δt = solution.δt)))
    println("after init!: ", lifecycle(sim))
    step!(sim; t_plus = 1)
    println("after step!: ", lifecycle(sim))
    show(stdout, MIME"text/plain"(), sim); println()
    run!(sim; t_end = 2.0)
    println("after run! to t_end: ", lifecycle(sim))
end

# 2. Chapter 4: the linear continuous loop's peak, no delay, against the nonlinear 0.07991.
let sim = Simulation(Longitudinal(); Δt_frame = 1//100)
    trim!(sim, level_flight(); baseline = set())
    open_loop = labeled(linearize(sim, longitudinal_taps()))
    states = [:V, :γ, :θ, :q]
    A = open_loop.A[states, states]; b = open_loop.B[states, :δe]; c = [0 0 1 0]
    Kp, Ki = -2.0, -1.0
    A_cl = [A - Kp * b * c b; -Ki * c 0]; B_cl = [Kp * b; Ki]; C_cl = [c 0]
    step_lin(t) = 0.05 * (C_cl * (A_cl \ ((exp(A_cl * t) - I) * B_cl)))[1]
    println("linear continuous peak: ", solution.θ + maximum(step_lin, 0:0.001:9))
    # full-sample delay (τ = T) for comparison
    for τ in (1 / 100, 1 / 50, 3 / 100)
        A_d = [A + Kp * b * c -b 2b; -Ki * c 0 0; -2Kp / τ * c 2 / τ -2 / τ]
        B_d = [-Kp * b; Ki; 2Kp / τ]; C_d = [c 0 0]
        sd(t) = 0.05 * (C_d * (A_d \ ((exp(A_d * t) - I) * B_d)))[1]
        println("Padé τ = $τ peak: ", solution.θ + maximum(sd, 0:0.001:9))
    end
end

# 3. Chapter 6: the throttle's standby gap over [8, 30) as the elevator's window; and over [0, 30).
fly_by_hand!(sim) = begin
    step!(sim; t_plus = 5); stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; t_plus = 2); stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; t_plus = 23); stage!(sim, "engage" => true)
end
let sim = Simulation(piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
    init!(sim, hand_flown(solution)); fly_by_hand!(sim); run!(sim; t_end = 40)
    f = series(sim, reads(δt = get_output("selection/select_δt"), δt_auto = get_output("cascade/V_ctl", :u),
                          δe = get_output("selection/select_δe"), δe_auto = get_output("cascade/q_ctl", :u)))
    w(a, z) = a .<= f.t .< z
    println("δt gap [8,30): ", maximum(abs, (f.δt_auto - f.δt)[w(8, 30)]), "  [5,30): ",
            maximum(abs, (f.δt_auto - f.δt)[w(5, 30)]), "  [0,5): ", maximum(abs, (f.δt_auto - f.δt)[w(0, 5)]))
    println("δe gap [0,8): ", maximum(abs, (f.δe_auto - f.δe)[w(0, 8)]), "  [5,8): ", maximum(abs, (f.δe_auto - f.δe)[w(5, 8)]))
end

# 4. Chapter 7: the tracking error over the descent windows.
let flight = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
    init!(flight, at("vehicle", hand_flown(solution)))
    fly_by_hand!(flight)
    step!(flight; t_plus = 30)
    h_ref = 1000.0
    while lifecycle(flight) !== :stopped
        h_ref -= 0.15; stage!(flight, "h_ref" => h_ref); step!(flight; t_plus = 1//10)
    end
    t_stop = termination(flight).t
    d = series(flight, reads(h = get_output("vehicle/plant", :h), h_ref = get_input_face("h_ref")))
    e = d.h - d.h_ref
    w(a, z) = a .<= d.t .< z
    for (a, z) in ((60, 70), (70, 100), (100, 160), (160, t_stop - 1), (t_stop - 1, t_stop + 1))
        println("tracking error [$a, $z): ", maximum(abs, e[w(a, z)]))
    end
    println("log spacing at end (ms): ", unique(round.(diff(d.t[end-5000:end]) .* 1000; digits = 3)))
    println("log spacing over all (ms): ", unique(round.(diff(d.t) .* 1000; digits = 3)))
end
