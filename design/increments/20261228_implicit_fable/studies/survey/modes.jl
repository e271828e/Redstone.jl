# H4_n20: is the ringing of each mode damped wrongly? RMS of the modal rate over 200-sample windows, ratio to the reference.
include("survey.jl")
ref = deserialize("refs/H4_n20.jls"); con = Dict(SCENARIOS)["H4_n20"]
rms(U, i, w) = sqrt(sum(abs2, U[k][i] for k in w) / length(w))
w1 = 52:75; w2 = 76:100                          # t in about 1.0 to 1.5 and 1.5 to 2.0, after the store release at t = 1
@printf "%-15s %-6s | rate RMS over the reference: mode 350 rad/s [1,1.5] [1.5,2] | mode 102 rad/s | mode 30 rad/s | err_rng tick | steps\n" "method" "rtol"
for m in METHODS, (r, a) in ((1e-3, 1e-6), (1e-6, 1e-9))
    (m[1] in ("ROCK4", "ROS2", "ImplicitEuler")) && r == 1e-6 && continue
    q = try run1("H4_n20", con, m[4], r, a) catch; continue end
    q.ret == "Success" || continue
    U = q.sol.u; f(i, w) = rms(U, i, w) / rms(ref.U, i, w); R = reduce(hcat, ref.U); rg = maximum(abs, R, dims=2)[:]
    e = maximum(maximum(abs.(x .- y) ./ (a .+ r .* rg)) for (x, y) in zip(q.tcb.X, ref.X))
    @printf "%-15s %-6g | %6.3f %6.3f | %6.3f %6.3f | %6.3f %6.3f | %9.3g | %d+%d\n" m[1] r f(20, w1) f(20, w2) f(18, w1) f(18, w2) f(16, w1) f(16, w2) e q.s.naccept q.s.nreject
end
