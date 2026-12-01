# The steady-state gain from the references to the tracker's integral states, under several K_fwd.
include(joinpath(@__DIR__, "r02_dc_margins.jl"))
function closed_of(g)
    loop = Simulation(loop_of(g); Δt_frame = 1//100)
    init!(loop, combine(set(u = (h_ref = 1000.0, V_ref = 50.0)), at("plant", set(x = (θ = solution.θ,)))))
    linearize(loop, taps(x = merge(xs, (q_δe = get_state("lqr", "[1]"), q_δt = get_state("lqr", "[2]"))),
                         u = (h_ref = get_input_face(:h_ref), V_ref = get_input_face(:V_ref)),
                         y = (h = get_output("plant", :h), V = get_output("plant", :V))))
end
M = inv([lin.A lin.B; lin.C lin.D]); M22 = M[6:7, 6:7]
for (label, g) in (("as designed", gains), ("K_fwd zeroed", (; gains..., K_fwd = zero(gains.K_fwd))),
                   ("K_fwd tripled", (; gains..., K_fwd = 3 * gains.K_fwd)),
                   ("K_fwd = M_22", (; gains..., K_fwd = SMatrix{2, 2}(M22))))
    closed = closed_of(g)
    block = -(closed.A \ closed.B)[6:7, :]
    @printf("%-14s labels %s  max |entry| %.3e\n", label, closed.x_labels[6:7], maximum(abs, block))
    label == "as designed" && (display(block); display(-(closed.A \ closed.B)[[1, 5], :]))
end
