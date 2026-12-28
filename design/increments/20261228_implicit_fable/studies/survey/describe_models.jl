# Simulates each scenario with an accurate method, prints ranges and Jacobian eigenvalues.
include(joinpath(@__DIR__, "models.jl")); using .StiffModels
using OrdinaryDiffEqRosenbrock, SciMLBase, ForwardDiff, LinearAlgebra, Printf
function march(con; reltol=1e-7, abstol=1e-9, probes=())
    f!, x0, p, tspan, ticks = con()
    xs = Float64[]; ts = Float64[]; X = Vector{Float64}[]; J = []
    x = copy(x0); t = tspan[1]
    segs = ticks === nothing ? collect(range(tspan..., length=201)) : collect(tspan[1]:ticks.period:tspan[2]+1e-9)
    for k in 1:length(segs)-1
        ticks === nothing || ticks.tick!(p, x, segs[k])
        any(abs(segs[k]-q) < (segs[2]-segs[1])/2 for q in probes) &&
            push!(J, (segs[k], ForwardDiff.jacobian((dx,x)->f!(dx,x,p,segs[k]), similar(x), x)))
        s = solve(ODEProblem(f!, x, (segs[k], segs[k+1]), p), Rodas5P(); reltol, abstol, save_everystep=false)
        SciMLBase.successful_retcode(s) || error("fail at $(segs[k]) $(s.retcode)")
        x = s.u[end]; push!(ts, segs[k+1]); push!(X, x)
    end
    ts, reduce(hcat, X), J
end
for (name, con) in SCENARIOS
    ts0 = con()[4]; T = ts0[2]
    try
        ts, X, J = march(con; probes=(0.3T, 0.95T))
        println("== $name  n=$(size(X,1)) tspan=$ts0 tick=$(con()[5]===nothing ? "none" : con()[5].period)")
        println("  min   ", join((@sprintf("%.3g",v) for v in minimum(X,dims=2)[1:min(end,14)]), " "))
        println("  max   ", join((@sprintf("%.3g",v) for v in maximum(X,dims=2)[1:min(end,14)]), " "))
        println("  final ", join((@sprintf("%.3g",v) for v in X[1:min(end,14),end]), " "))
        for (t, j) in J
            e = sort(eigvals(j), by=abs, rev=true)
            println("  eig t=$(round(t,digits=3)): ", join((abs(imag(z))>1e-9 ? @sprintf("%.3g%+.3gi",real(z),imag(z)) : @sprintf("%.3g",real(z)) for z in e if imag(z) >= -1e-9), "  "))
        end
    catch e
        println("== $name FAILED ", first(sprint(showerror,e),300))
    end
end
