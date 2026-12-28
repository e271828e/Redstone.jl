# Every method must take the same steps when time is measured in other units.
ARGS2=copy(ARGS); empty!(ARGS); include("survey.jl")
function van!(dx,x,p,t); l,w,u=p; dx[1]=x[2]/u; dx[2]=(-l*(x[2]+x[1]+0.3x[1]^3-cos(w*t/u)))/u; nothing; end
@printf "%-15s %s\n" "method" "accepted/rejected and err/tol with time in units of 1, 1e-3, 1e3"
for m in METHODS
  print(rpad(m[1],15))
  for u in (1.0,1e-3,1e3)
    pr=ODEProblem(ODEFunction{true,SciMLBase.FullSpecialize}(van!),[1.0,0.0],(0.0,10.0u),(200.0,2.0,u))
    ex=solve(pr,Rodas5P(autodiff=AD);reltol=1e-12,abstol=1e-13,save_everystep=false).u[end]
    s=solve(pr,m[4];reltol=1e-3,abstol=1e-6,internalnorm=maxn,save_everystep=false,dt=0.001u,verbose=NOVERB)
    print(@sprintf("  %5d/%-4d %-9.3g",s.stats.naccept,s.stats.nreject,maximum(abs.(s.u[end].-ex)./(1e-6 .+1e-3 .*abs.(ex)))))
  end; println()
end
