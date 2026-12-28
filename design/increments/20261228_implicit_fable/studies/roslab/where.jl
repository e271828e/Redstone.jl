# Where the budget is spent: the attempts of one step, h and the scaled error, for Rodas5P and others.
include("fcommon.jl")
# replays the longest cascades by re-solving from the recorded step starts
for (name, m) in (("H1_1e4_50Hz", "Rodas5P"), ("satloop", "Rodas5P"), ("H5_1e4", "Rodas5P"), ("H1_1e4_50Hz", "ROS34PW2"), ("satloop", "Rodas4P2"))
    P0, ref = loadref(name); P = fwscale(P0, 1e-3, 1e-6); T = M.tab(m)
    r = M.solve(P, T; jac=:fd, record=true)
    # the proposal that opened each step is bounded by ten times the last step; count the shrink to the accepted one
    shr = [(r.recs[i-1].h/r.recs[i].h, i) for i in 2:length(r.recs)]; sort!(shr, rev=true)
    ft = count(z -> r.recs[z[2]].first, shr[1:30]); println("$name $m: of the 30 strongest cuts between two steps, $ft follow a tick; steps ", length(r.recs))
    for (s, i) in shr[1:2]
        z = r.recs[i]; k = T.k; h = r.recs[i-1].h*4; print("  t=$(round(z.t, digits=5)) after a tick: $(z.first), previous h $(round(r.recs[i-1].h, sigdigits=3)), accepted $(round(z.h, sigdigits=3)); scaled error against h: ")
        J = zeros(length(P.x0), length(P.x0)); M.jac_exact!(J, P, z.x0, z.u, z.t); U = [similar(z.x0) for _ in 1:M.nstages(T)]; x1 = similar(z.x0); e = similar(z.x0)
        for q in 0:0.7:6.3
            hh = r.recs[i-1].h*10.0^-q; F = lu(I/(hh*T.γ) - J); M.attempt!(U, x1, e, T, P, F, hh, z.t, z.x0, z.u, z.f0, M.ft_exact(P, z.x0, z.u, z.t), M.Stats())
            en = M.errnorm(e, z.x0, x1, 1e-3, 1e-6); w = argmax(abs.(e) ./ (1e-6 .+ 1e-3 .* max.(abs.(z.x0), abs.(x1)))); @printf("%.0e:%.2g[%d] ", hh, en, w)
        end; println()
    end
end
