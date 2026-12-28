# Question 9: lightly damped modes.
include("common.jl")
println("The estimate over the true error of one step, on x' = iw x (damping 0.02), and the amplitude kept, |R|")
@printf("%-10s", "w*h"); zs = [0.5, 1, 2, 3, 5, 10, 30, 100]; foreach(z -> @printf("%15.1f", z), zs); println()
for T in M.METHODS
    @printf("%-10s", T.name)
    for y in zs
        z = y*(-0.02 + im*sqrt(1 - 0.02^2)); R = M.stability(T, z); est = abs(M.stability(T, z; w=T.e) - 1)
        @printf("  %6.3f/%6.3f", est/abs(R - exp(z)), abs(R))
    end; println()
end
println("exact |e^z| ", join([@sprintf("%.3f", exp(-0.02y)) for y in zs], " "))
# A free mode of 350 rad/s beside a slow state. The amplitude is given in multiples of the absolute tolerance on the displacement.
w = 350.0
mk(A) = M.Prob(name="free", x0=[1.0, A, 0.0], tend=0.3, f! = (dx, x, u, t) -> (dx[1] = -x[1] + x[2]; dx[2] = x[3]; dx[3] = -w^2*x[2] - 0.04w*x[3]; nothing))
println("\nFree mode at 350 rad/s, damping 0.02, over 0.3 s (17 periods, true decay to 0.12). Ratio of the energy amplitude to the truth at t = 0.1 | at the end; steps per period; error in tolerances")
amp(x) = hypot(x[2], x[3]/w)
for (rt, at) in TOLS, A in (1e-6, 1e-5, 1e-4, 1e-2)
    P = mk(A); ref = M.reference(P)
    @printf("rtol %.0e A %.0e\n", rt, A)
    for n in ("ode23s", "Rodas23W", "Rodas3P", "ROS34PW2", "ROS34PRw", "Rodas4P", "Rodas5P")
        r = M.solve(P, M.tab(n); rt, at); i = searchsortedfirst(r.ts, 0.1)
        @printf("   %-9s %6.3f | %6.3f   steps/period %5.1f   err %.2g\n", n, amp(r.xs[i])/amp(ref(r.ts[i])), amp(r.xs[end])/amp(ref(0.3)), r.st.acc/(0.3*w/2pi), M.achieved(r, ref, rt, at))
    end
end
# A step force at a tick excites the modes of the closed loop.
println("\nClosed loops: peak and rms of each mode's displacement against the truth, sampled at the ticks")
for (name, idx) in (("modes", [3, 5, 7, 9]), ("H4_n20", [15, 17, 19])), (rt, at) in TOLS
    P, ref = loadref(name); nt = M.nticks(P); tr = [ref(k*P.period) for k in 1:nt]
    for n in ("ode23s", "Rodas23W", "Rodas3P", "ROS34PW2", "ROS34PRw", "Rodas4P", "Rodas5P")
        r = M.solve(P, M.tab(n); rt, at); xs = [r.xs[searchsortedfirst(r.ts, k*P.period - 1e-9)] for k in 1:nt]
        print(rpad("$name $rt $n", 26), " steps/tick ", round(r.st.acc/nt, digits=1), "  rms ratio ")
        for i in idx; @printf(" %6.3f", sqrt(sum(x[i]^2 for x in xs)/sum(x[i]^2 for x in tr))); end
        print("   rms error over rms ")
        for i in idx; @printf(" %6.3f", sqrt(sum((x[i]-y[i])^2 for (x, y) in zip(xs, tr))/sum(x[i]^2 for x in tr))); end
        println()
    end
end
println("\nThe same mode, A = 1e-4 (velocity amplitude 0.035), at rtol 1e-3 and a loose absolute tolerance")
for at in (1e-3, 1e-2, 1e-1)
    P = mk(1e-4); ref = M.reference(P)
    for n in ("ode23s", "Rodas3P", "ROS34PW2", "Rodas4P", "Rodas5P")
        r = M.solve(P, M.tab(n); rt=1e-3, at); i = searchsortedfirst(r.ts, 0.1)
        @printf("   atol %.0e %-9s amplitude over the truth %6.3f at %.3f s | %6.3f at the end   steps/period %5.2f   err %.2g\n", at, n, amp(r.xs[i])/amp(ref(r.ts[i])), r.ts[i], amp(r.xs[end])/amp(ref(0.3)), r.st.acc/(0.3*w/2pi), M.achieved(r, ref, 1e-3, at))
    end
end
