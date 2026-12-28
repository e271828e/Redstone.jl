# The order of each dense output at interior points: local error of one step, exact and arbitrary Jacobian. A slope of p+1 means order p.
include("common.jl")
src = read(joinpath(@__DIR__, "dense.jl"), String)
a = findfirst("\"\"\"\nA second-order", src)[1]; b = findfirst("for n in (\"ROS34PW2\"", src)[1]-1; include_string(Main, src[a:b])
f!(dx, x, u, t) = (dx[1] = x[1]*(1 - x[2]) + 0.1x[3]; dx[2] = x[2]*(x[1] - 1.5); dx[3] = sin(x[1]) - x[3]^2*x[2]; nothing)
wrong(J) = (J .= [0.7 -1.3 0.4; 2.1 -0.6 -0.9; -1.1 0.8 0.3])
for m in ("ode23s", "Rodas23W", "Rodas3P", "ROS34PW2", "ROS34PRw", "Rodas4P", "Rodas4P2", "Rodas4PW", "Rodas5P")
    T = M.tab(m); d = dense_of(T); print(rpad(m, 10))
    for (lab, jac) in (("exact", :exact), ("wrong", wrong)), θ in (0.3, 0.7)
        e = map((0.04, 0.02)) do h
            P = M.Prob(name="o", f! = f!, x0=[1.2, 0.8, 0.5], tend=h); z = M.solve(P, T; fixed=h, record=true, jac).recs[1]
            maximum(abs, z.x0 .+ sum(d(θ)[i] .* z.U[i] for i in eachindex(z.U)) .- M.step_to(P, 0.0, z.x0, z.u, θ*h, 8))
        end
        @printf("  %s θ=%.1f slope %.2f", lab, θ, log2(e[1]/e[2]))
    end; println()
end
