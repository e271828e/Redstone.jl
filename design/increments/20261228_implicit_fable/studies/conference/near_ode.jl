# Conference probe: the other side's "near a singular slope" flow under OrdinaryDiffEq's own methods, to tell
# the method's behaviour from our code's. x' = (1, 0, -0.1·atan(x3, x1)) from (δ, 0, δ) over 1 s.
using OrdinaryDiffEqRosenbrock, OrdinaryDiffEqFIRK, OrdinaryDiffEqTsit5, SciMLBase, Printf
f!(du, u, p, t) = (du[1] = 1.0; du[2] = 0.0; du[3] = -0.1 * atan(u[3], u[1]); nothing)
run(alg, δ, tol) = solve(ODEProblem(f!, [δ, 0.0, δ], (0.0, 1.0)), alg; reltol = tol, abstol = 1e-3tol, save_everystep = false)
for δ in (1e-7, 1e-10, 1e-14)
    ref = run(Tsit5(), δ, 1e-13).u[end]
    for tol in (1e-3, 1e-6), (name, alg) in (("Rodas5P", Rodas5P()), ("Rodas4P2", Rodas4P2()), ("ROS34PW2", ROS34PW2()), ("Rosenbrock23", Rosenbrock23()), ("RadauIIA5", RadauIIA5()), ("Tsit5", Tsit5()))
        r = try
            s = run(alg, δ, tol); x = s.u[end]
            @sprintf("%9.3g tol, %d steps, %d rejected", maximum(abs.(x .- ref) ./ (1e-3tol .+ tol .* abs.(ref))), s.stats.naccept, s.stats.nreject)
        catch err
            "throws " * first(sprint(showerror, err), 80)
        end
        @printf("δ=%.0e tol=%.0e %-13s %s\n", δ, tol, name, r)
    end
end
