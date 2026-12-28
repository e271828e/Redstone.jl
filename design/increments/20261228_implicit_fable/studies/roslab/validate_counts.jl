include("rosenbrock.jl"); using .Ros, LinearAlgebra, Printf
const M = Ros
include("problems.jl")
import OrdinaryDiffEqRosenbrock as R
import OrdinaryDiffEqFIRK as FI
using OrdinaryDiffEq: ODEProblem, solve
algs = Dict("ode23s"=>R.Rosenbrock23(), "Rodas23W"=>R.Rodas23W(max_jac_age=1), "ROS3P"=>R.ROS3P(), "Rodas3"=>R.Rodas3(), "Rodas3P"=>R.Rodas3P(),
    "ROS34PW1a"=>R.ROS34PW1a(max_jac_age=1), "ROS34PW2"=>R.ROS34PW2(max_jac_age=1), "ROS34PW3"=>R.ROS34PW3(max_jac_age=1), "ROS34PRw"=>R.ROS34PRw(max_jac_age=1), "ROS3PRL2"=>R.ROS3PRL2(),
    "ROS2S"=>R.ROS2S(max_jac_age=1), "ROS2PR"=>R.ROS2PR(), "Rodas4PW"=>R.Rodas4PW(max_jac_age=1),
    "Rodas4"=>R.Rodas4(), "Rodas4P"=>R.Rodas4P(), "Rodas4P2"=>R.Rodas4P2(), "Rodas5P"=>R.Rodas5P())
# the reference against RadauIIA5 at the end point, tick by tick
for P in ownprobs
    t0 = time(); ref = M.reference(P); w = time() - t0
    x = copy(P.x0); u = copy(P.u0); worst = 0.0
    nt = M.nticks(P); per = nt == 0 ? P.tend : P.period
    for k in 0:max(nt, 1)-1
        P.tick!(u, x, k*per, k); uu = copy(u)
        s = solve(ODEProblem((d, y, p, t) -> P.f!(d, y, uu, t), x, (k*per, (k+1)*per)), FI.RadauIIA5(); reltol=1e-11, abstol=1e-13, save_everystep=false)
        x = s.u[end]; xr = ref((k+1)*per)
        worst = max(worst, maximum(abs.(x .- xr) ./ (1e-9 .+ 1e-6 .* abs.(xr))))
    end
    @printf("%-13s n=%2d ref steps %7d in %5.1f s; Radau against it, in units of the 1e-6 tolerance: %.1e\n", P.name, length(P.x0), length(ref.ts)-1, w, worst); flush(stdout)
end
println("\nacc/rej, lab with the framework's control | lab with OrdinaryDiffEq's reading | OrdinaryDiffEq, max norm")
for name in ("vdp", "robertson"), (rt, at) in ((1e-3, 1e-6), (1e-6, 1e-9)), T in M.METHODS
    P = ownprob(name)
    a = M.solve(P, T; rt, at).st
    c = M.solve(P, T; rt, at, ctrl=:PKG).st
    b = "-"
    if haskey(algs, T.name)
        s = solve(ODEProblem((d, y, p, t) -> P.f!(d, y, Float64[], t), P.x0, (0.0, P.tend)), algs[T.name]; reltol=rt, abstol=at, internalnorm=(v, t) -> maximum(abs, v), save_everystep=false, maxiters=10^7)
        b = "$(s.stats.naccept)/$(s.stats.nreject) $(s.retcode)"
    end
    @printf("%-10s %.0e %-10s %6d/%-5d %6d/%-5d %s\n", name, rt, T.name, a.acc, a.rej, c.acc, c.rej, b); flush(stdout)
end
