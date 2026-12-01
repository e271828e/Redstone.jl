include(joinpath(@__DIR__, "common.jl"))
base = flight_modes(solution, linearization)
for start in (TRACKER, CASCADE)
    sim = fly(base, Any[(5.0, "h_ref" => 1050.0)]; start, t_end = 30.0)
    t = logged_times(sim); u_raw = logged_signal(sim, "tracker/lqr", :u_raw); sel = logged_face(sim, "selection", :δt)
    trk = logged_face(sim, "tracker", :δe)
    k = argmin(first.(u_raw)); on = findall(==(-0.5), trk); full = findall(>=(1.0), sel)
    @printf("%s: min u_raw δe %.4f at %.4f; tracker δe at -0.5 over [%.4f, %.4f] (%d snaps); selected δt at 1 over [%.3f, %.3f]\n",
            start, u_raw[k][1], t[k], t[first(on)], t[last(on)], length(on), isempty(full) ? NaN : t[first(full)], isempty(full) ? NaN : t[last(full)])
end
