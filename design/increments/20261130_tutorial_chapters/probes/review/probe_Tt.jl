# Chapter 6's page numbers under the cascade's Tt at 0.02 (nominal), 0.03 and 0.05, the two surviving mutants.
#   julia --startup-file=no --project=docs ../tutorial_3_review_probes/probe_Tt.jl
for Tt in ("0.02", "0.03", "0.05")
    src = replace(read(joinpath(@__DIR__, "longitudinal_upto_approach.jl"), String),
                  "Tt = 0.02, hold = true" => "Tt = $Tt, hold = true")
    m = Module(Symbol("Tt_", replace(Tt, "." => "_")))
    Core.eval(m, quote
        using Redstone
        import Redstone: AbstractComponent, StateEvent, x_init, m_init, s_init, u_types, y_types, y_state, y_direct,
            x_deriv, state_events, set, at, combine, TrimProblem, reads, get_state, get_deriv, get_input_face, get_output,
            taps, Absolute, Relative, Group, input_passthrough
        import Redstone.Library: Constant, StopRequest, GaussianWhiteNoise, Switch, UnitDelay, RateLimiter, FirstOrderLag,
            PID, DiscretePID
    end)
    include_string(m, src)
    Core.eval(m, quote
        import Redstone: Simulation, trim!, init!, step!, stage!, run!, series
        solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution
        sim = Simulation(piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
        init!(sim, hand_flown(solution))
        step!(sim; t_plus = 5); stage!(sim, "δe_pilot" => solution.δe - 0.02)
        step!(sim; t_plus = 2); stage!(sim, "δe_pilot" => solution.δe)
        step!(sim; t_plus = 23); stage!(sim, "engage" => true)
        run!(sim; t_end = 90)
        f = series(sim, reads(engaged = get_output("selection/latch"), δe = get_output("selection/select_δe"),
                              δt = get_output("selection/select_δt"), δe_auto = get_output("cascade/q_ctl", :u),
                              δt_auto = get_output("cascade/V_ctl", :u), h = get_output("plant", :h)))
        w(a, z) = a .<= f.t .< z
        k = findfirst(f.engaged)
        println($Tt, " => ", (gap_δe = maximum(abs, (f.δe_auto - f.δe)[w(8, 30)]), gap_δt = maximum(abs, (f.δt_auto - f.δt)[w(5, 30)]),
                 jump_δe = f.δe[k] - f.δe[k - 1], jump_δt = f.δt[k] - f.δt[k - 1],
                 steady = maximum(abs, diff(f.δe[w(80, 90)])), held = maximum(abs, f.h[w(80, 90)] .- 1000)))
    end)
end
