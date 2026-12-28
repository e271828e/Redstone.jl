# Question 2, the outliers: is a large error on H3 due to the differences, or to luck at a kink?
# The tolerance is jittered by 1 % per run, 40 runs, with each Jacobian.
include("common.jl")
for name in ("H3_1e4", "satloop", "H5_1e4"), m in ("ode23s", "Rodas3P", "ROS34PW2", "ROS34PRw", "Rodas4P", "Rodas4P2", "Rodas5P"), (rt, at) in TOLS
    P, ref = loadref(name)
    print(rpad("$name $m $rt", 26))
    for jac in (:exact, :fd)
        e = [(r = M.solve(P, M.tab(m); rt=rt*(1+0.01k), at=at*(1+0.01k), jac); M.achieved(r, ref, rt, at)) for k in 0:39]
        @printf("  %-5s median %8.3g  p90 %8.3g  max %8.3g  above 20x median: %d", jac, median(e), quantile(e, .9), maximum(e), count(>(20median(e)), e))
    end
    println()
end
