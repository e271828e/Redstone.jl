# The mechanism and the candidate sign, on near2.jl's six models at reltol 1e-3 and 1e-6.
# Rule for the sign, set before the run: it works if one threshold pair flags every failing start and no other:
# h·|J0| > 10 and |J1| < |J0|/1000, over the first step taken.
src = read("near2.jl", String); include_string(Main, first(split(src, "(name, f, mk) =")))
for (name, f, mk) in MODELS, tol in (1e-3, 1e-6)
    hit = miss = vain = 0; note = ""
    for e in 4:0.5:16
        δ = 10.0^-e
        ref = go(f, mk(δ), DP5(1e-11, 1e-14)); x = go(f, mk(δ), Rodas5P(tol, 1e-3tol))
        fails = maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref))) > 10
        m = Redstone.Model(V(f, mk(δ)); h_max = 1, h_min = 1//10^12, algorithm = Rodas5P(tol, 1e-3tol)); init!(m)
        Redstone.step!(m); J = m.stepper.jacobian; J0 = maximum(abs, J.by_state); h = m.executor.clock.t
        J1 = maximum(abs, filter(isfinite, Redstone.flow_jacobian!(J, m.executor).by_state))
        flag = h * J0 > 10 && J1 < J0 / 1000
        hit += fails && flag; miss += fails && !flag; vain += !fails && flag
        e == 10 && (note = @sprintf("at δ=1e-10: h %.1e, |J0| %.1e, |J1| %.1e, w/u after the step %.3g", h, J0, J1, m.executor.xbuf[2] / m.executor.xbuf[1]))
    end
    @printf("%-46s %.0e caught %2d missed %2d in vain %2d   %s\n", name, tol, hit, miss, vain, note)
end
