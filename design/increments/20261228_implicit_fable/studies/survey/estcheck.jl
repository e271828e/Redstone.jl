# Is the SDIRK error estimate scaled by the step? One step on x' = -l (x - cos(w t)), several time units.
include("common.jl")
g!(dx,x,p,t)=(dx[1]=-p[1]*(x[1]-cos(p[2]*t)); nothing)
for (nm,A) in (("TRBDF2",TRBDF2),("Kvaerno3",Kvaerno3),("KenCarp3",KenCarp3),("KenCarp4",KenCarp4),("Kvaerno5",Kvaerno5)), sm in (true,false)
  print(rpad("$nm smooth=$sm",24))
  for unit in (1.0,1e-3,1e3)    # the same problem with time measured in other units
    prob=ODEProblem(ODEFunction{true,SciMLBase.FullSpecialize}(g!),[2.0],(0.0,10.0*unit),(1.0/unit,1.0/unit))
    r(k)=solve(prob,k;reltol=1e-3,abstol=1e-6,internalnorm=maxn,save_everystep=false,dt=0.01unit)
    s=r(A(autodiff=AutoForwardDiff(),smooth_est=sm)); ex=solve(prob,Rodas5P();reltol=1e-12,abstol=1e-13,save_everystep=false)
    print(@sprintf("  unit %-6g acc %4d rej %3d err/tol %-9.3g",unit,s.stats.naccept,s.stats.nreject,abs(s.u[end][1]-ex.u[end][1])/(1e-6+1e-3abs(ex.u[end][1]))))
  end; println()
end
