# Follow-up b: one step of h = 0.02 from a state exactly on a jump.
include("fcommon.jl")
function one(P, T, h, jac)
    r = M.solve(P, T; fixed=h, record=true, jac); r.recs[1]
end
S(; f, x0) = with(M.Prob(name="one", f! = f, x0=x0, tend=0.02); scale=fill(1e-3, length(x0)))
diagneg = S(x0=[0.0], f=(dx, x, u, t) -> (dx[1] = 2 - 0.5sign(x[1]); nothing))            # friction
diagpos = S(x0=[0.0], f=(dx, x, u, t) -> (dx[1] = 2 + 0.5sign(x[1]); nothing))
offmove = S(x0=[1 - sqrt(eps())/2, 0.0], f=(dx, x, u, t) -> (dx[1] = -0.2; dx[2] = (x[1] > 1 ? 1.0 : 0.0) - x[2]; nothing))   # not stiff, the source leaves the jump
offstill = S(x0=[1 - sqrt(eps())/2, 0.0], f=(dx, x, u, t) -> (dx[1] = zero(x[1]); dx[2] = (x[1] > 1 ? 1.0 : 0.0) + 0.3 - x[2]; nothing))
println("the step's change of each state over the true one, and the scaled error at (1e-3, 1e-6)")
for (n, P, tr) in (("negative diagonal", diagneg, [0.03]), ("positive diagonal", diagpos, [0.05]), ("off the diagonal, source moving", offmove, [-0.004, 0.0]), ("off the diagonal, source at rest", offstill, [0.0, 0.3*(1 - exp(-0.02))]))
    println(n)
    for m in ("ode23s", "ROS3P", FM...)
        z = one(P, M.tab(m), 0.02, :fd); d = z.x1 - z.x0
        println("   ", rpad(m, 9), " change ", join([@sprintf("%.3g", v) for v in d], ", "), "  true ", join([@sprintf("%.3g", v) for v in tr], ", "), "   scaled error ", @sprintf("%.3g", z.err*1.0), "  accepted ", M.errnorm(sum(M.tab(m).e[i] .* z.U[i] for i in eachindex(z.U)), z.x0, z.x1, 1e-3, 1e-6) <= 1)
    end
end
