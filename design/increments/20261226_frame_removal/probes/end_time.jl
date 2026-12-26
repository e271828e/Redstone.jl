# An end time declared after a rejected attempt had crossed it, against one known from the start.
# It redefines parts of the loop in its own session. One long frame stands for no frame.
# From the repo's root: julia --project=test <this file>
include("models.jl")
const STOP = Ref(Inf); const ARMED = Ref(0.0); const ATT = Tuple{Float64,Float64,Bool}[]
@eval Redstone function _frame_steps!(model::Model, k::Int, hooks::FrameHooks)
    exec, clock = model.exec, model.exec.clock
    model.floor_reported = false
    while true
        t = clock.t
        stop = t ≥ $ARMED[] ? $STOP[] : Inf
        far = t + 1000.0
        cutto(h) = t + h > stop ? stop - t : h
        h = cutto(_shaped(model, propose(model.stepper), t, far))
        while true          # the attempts, each retry shaped and then cut
            ok = attempt!(model.stepper, model, h); push!($ATT, (t, t + h, ok))
            ok && break
            copyto!(exec.xbuf, first(start_point(model.stepper))); clock.t = t
            h = cutto(_shaped(model, propose(model.stepper), t, far))
        end
        copyto!(exec.xbuf, end_point(model.stepper))
        clock.t = t + h ≥ stop ? stop : t + h
        boundary!(model, OFF_TICK)
        settled!(hooks) && return true
        model.fresh = true
    end
end
rd(m) = (state(m, "c").p, state(m, "c").v)
go(T, stop, armed) = (STOP[] = stop; ARMED[] = armed; empty!(ATT);
    last(fly(osc, rd; stop = T, algorithm = BS3(), h_min = 1//10^6, Δt_frame = 1000, h_max = 1, localization_budget = 1)))

go(60.0, Inf, 0.0)
rej = [(ATT[i][1], ATT[i][2], ATT[i+1][2]) for i in 1:length(ATT)-1 if !ATT[i][3] && ATT[i+1][1] == ATT[i][1]]
(t, reached, ended) = rej[end]
T = ended + 0.5 * (reached - ended)
println("T = ", T, "  step starts at ", t)
for (name, armed) in (("declared after that step", ended), ("known from the start", 0.0))
    l = go(T, T, armed)
    println("== ", name)
    for (a, b, ok) in ATT
        a ≥ t - 0.07 && println("  try ", round(a; digits = 5), " -> ", round(b; digits = 5), "  h = ", round(b - a; digits = 5), ok ? "  accepted" : "  rejected")
    end
    println("  final: ", l[end])
end
