# The design study, third pass, in the framework on the built model, measured state and noise on:
# the chapter's figures for each shortlisted design, and the added command delay it tolerates, by a
# `Delay` of K base ticks between `selection` and `actuators`.
include(joinpath(@__DIR__, "h_common.jl")); include(joinpath(@__DIR__, "h_candidates.jl"))
include(joinpath(@__DIR__, "variants.jl")); include(joinpath(@__DIR__, "scenarios.jl"))
import Redstone.Library: Delay

function candidate_model(e; rate = 1, K = 0)
    base = flight_modes(solution, linearization)
    children = merge(base.children, (tracker = probe_tracker(linearization; rate, gains = gains_of(e)),))
    K == 0 && return Group(base; children)
    children = merge(children, (delay_δe = Delay(K = K, v0 = solution.δe), delay_δt = Delay(K = K, v0 = solution.δt)))
    wires = map(base.local_wires) do w
        w == ("selection/δe" => "actuators/δe_cmd") ? ("delay_δe/y" => "actuators/δe_cmd") :
        w == ("selection/δt" => "actuators/δt_cmd") ? ("delay_δt/y" => "actuators/δt_cmd") : w
    end
    Group(base; children, local_wires = (wires..., "selection/δe" => "delay_δe/u", "selection/δt" => "delay_δt/u"))
end

# A flight settles when the limiter's swing over its last quarter is under 0.08 rad and the
# altitude stays within 1 m of the reference there. A cycle swings 0.15 rad or more.
function settles_in_framework(model, h_step)
    t_end = h_step <= 50 ? 120.0 : h_step <= 100 ? 180.0 : 300.0
    sim = fly(model, step_writes(; h_step); start = TRACKER, t_end)
    t, h, lim = logged_times(sim), logged_signal(sim, "plant", :h), logged_signal(sim, "actuators/δe_limiter", "")
    late = t .>= 0.75t_end
    (maximum(lim[late]) - minimum(lim[late])) / 2 < 0.08 && maximum(abs, h[late] .- (1000 + h_step)) < 1
end
function framework_margin(e; rate)
    margin = -5
    for K in (0, 1, 2, 3, 4, 6, 8, 12, 16, 20)
        all(h_step -> settles_in_framework(candidate_model(e; rate, K), h_step), (50.0, 100.0, 200.0)) || break
        margin = 5K
    end
    margin
end

cascade_sim = fly(flight_modes(solution, linearization), step_writes(); start = CASCADE)
c = step_figures(cascade_sim)
@printf("cascade: peak %.3f settle %.1f s Vexc %.2f jitter δe %.4f actuator %.5f\n", c.peak, c.settle_1m, c.V_exc, c.jitter,
        largest_jump(logged_face(cascade_sim, "actuators", :δe), cascade_sim, 90, 100))
println("design                          | pole   | peak     settle  Vexc | jitter δe  actuator | C→T steady δe/δt   mid-climb δe/δt  | margin at 200 Hz, at 50 Hz (ms)")
for (label, e) in candidates
    model = candidate_model(e)
    sim = fly(model, step_writes(); start = TRACKER)
    f = step_figures(sim)
    jumps = map((60.0, 10.0)) do t
        writes = step_writes(); push!(writes, (t, "mode" => TRACKER))
        hf = handover_figures(fly(model, writes; start = CASCADE, t_end = t + 10), t, TRACKER)
        (hf.jump_δe, hf.jump_δt)
    end
    @printf("%-31s | %6.1f | %8.3f %5.1f s %5.2f | %.4f    %.5f  | %.4f / %.4f    %.4f / %.4f | %4d  %4d\n", label, real(design_poles(gains_of(e))[1]),
            f.peak, f.settle_1m, f.V_exc, f.jitter, largest_jump(logged_face(sim, "actuators", :δe), sim, 90, 100),
            jumps[1]..., jumps[2]..., framework_margin(e; rate = 1), framework_margin(e; rate = 4))
    flush(stdout)
end
