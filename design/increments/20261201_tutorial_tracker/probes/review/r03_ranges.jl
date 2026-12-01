# The range of the tracker's and the selected commands, to see whether the tracker's limits act.
include(joinpath(@__DIR__, "common.jl"))
base = flight_modes(solution, linearization)
for (label, start, writes, t_end) in (("cascade climb", CASCADE, Any[(5.0, "h_ref" => 1050.0)], 120.0),
                                     ("tracker climb", TRACKER, Any[(5.0, "h_ref" => 1050.0)], 120.0),
                                     ("tour", MANUAL, Any[pull_writes()..., (30.0, "mode" => CASCADE), (60.0, "h_ref" => 1050.0),
                                       (65.0, "mode" => TRACKER), (120.0, "mode" => CASCADE), (150.0, "mode" => TRACKER), (180.0, "mode" => MANUAL)], 190.0))
    sim = fly(base, writes; start, t_end)
    for (path, name) in (("tracker", :δe), ("tracker", :δt), ("selection", :δe), ("selection", :δt), ("cascade", :δt))
        y = logged_face(sim, path, name)
        @printf("%-14s %-9s %-3s min %.4f max %.4f\n", label, path, name, minimum(y), maximum(y))
    end
    u_raw = logged_signal(sim, "tracker/lqr", :u_raw)
    @printf("%-14s tracker u_raw δe min %.4f max %.4f; δt min %.4f max %.4f\n", label, minimum(first.(u_raw)), maximum(first.(u_raw)),
            minimum(last.(u_raw)), maximum(last.(u_raw)))
end
