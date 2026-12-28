include(joinpath(@__DIR__,"models.jl")); using .StiffModels
using OrdinaryDiffEqBDF, OrdinaryDiffEqRosenbrock, OrdinaryDiffEqSDIRK, OrdinaryDiffEqFIRK, OrdinaryDiffEqLowOrderRK, OrdinaryDiffEqTsit5, OrdinaryDiffEqStabilizedRK, OrdinaryDiffEqCore, SciMLBase, ForwardDiff, ADTypes, Printf
mutable struct C{F}; f::F; nr::Int; nd::Int; end
(c::C)(dx,x,p,t) = ((eltype(x)<:ForwardDiff.Dual || t isa ForwardDiff.Dual) ? (c.nd+=1) : (c.nr+=1); c.f(dx,x,p,t))
ad=AutoForwardDiff()
algs = [BS3(),DP5(),Tsit5(),RK4(),ROCK2(),ROCK4(),[A(autodiff=ad) for A in (Rosenbrock23,Rosenbrock32,ROS2,ROS2PR,ROS2S,ROS3P,Rodas3,Rodas3P,Rodas23W,ROS34PW1a,ROS34PW1b,ROS34PW2,ROS34PW3,ROS34PRw,ROS3PRL2,Rodas4,Rodas4P,Rodas5P,ImplicitEuler,Trapezoid,TRBDF2,Kvaerno3,KenCarp3,Kvaerno4,KenCarp4,Kvaerno5,ESDIRK54I8L2SA,RadauIIA5,QNDF,FBDF)]...]
@printf "%-16s %3s %5s | %5s %5s %5s %6s %6s %6s %5s %6s %5s %5s | %s\n" "alg" "ord" "fsal" "acc" "rej" "nf" "nrReal" "nDual" "njac" "nw" "nsolve" "nnl" "nncf" "retcode"
for alg in algs
  f!,x0,p,ts,_ = H1(rate=0, wf=1e3)
  c=C(f!,0,0)
  prob=ODEProblem(ODEFunction{true,SciMLBase.FullSpecialize}(c),x0,(0.0,1.0),p)
  integ = alg isa RK4 ? init(prob,alg;dt=1e-3,adaptive=false,save_everystep=false) : init(prob,alg;reltol=1e-3,abstol=1e-6,internalnorm=(u,t)->maximum(abs,u),save_everystep=false)
  c.nr=0;c.nd=0; s0=integ.stats.nf
  solve!(integ); s=integ.stats
  @printf "%-16s %3d %5s | %5d %5d %5d %6d %6d %6d %5d %6d %5d %5d | %s  (init nf %d)\n" first(split(string(nameof(typeof(alg))),"{")) SciMLBase.alg_order(alg) OrdinaryDiffEqCore.isfsal(alg) s.naccept s.nreject s.nf c.nr c.nd s.njacs s.nw s.nsolve s.nnonliniter s.nnonlinconvfail integ.sol.retcode s0
end
