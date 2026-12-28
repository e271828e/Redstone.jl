# Checks on H1_1e4_50Hz: step ends land on ticks; f! is evaluated anew at (t_tick, x, new held);
# and, per method, whether each step evaluates f! at its own start (for the no-FSAL correction).
include("common.jl")
mutable struct Log; f::Any; p::Any; calls::Vector{Tuple{Float64,Vector{Float64},Vector{Float64}}}; end
function (c::Log)(dx,x,_,t)
  if eltype(x)===Float64 && t isa Float64; push!(c.calls,(t,copy(x),copy(c.p.held))); end
  c.f(dx,x,c.p,t); nothing
end
algs=[BS3(),DP5(),Tsit5(),ROCK2(),ROCK4(),[A(autodiff=AD) for A in (Rosenbrock23,Rosenbrock32,ROS2,ROS2S,ROS3P,Rodas3,Rodas3P,Rodas23W,ROS34PW1a,ROS34PW1b,ROS34PW2,ROS34PW3,ROS34PRw,ROS3PRL2,Rodas4,Rodas4P,Rodas5P,ImplicitEuler,Trapezoid,TRBDF2,Kvaerno3,KenCarp3,Kvaerno4,KenCarp4,Kvaerno5,ESDIRK54I8L2SA,RadauIIA5,QNDF,FBDF)]...]
@printf "%-16s %6s %9s %12s %14s %12s\n" "alg" "steps" "tick hits" "anew@tick" "start eval" "QNDF order"
for alg in algs
  f!,x0,p,ts,tk=H1(wf=1e3)
  tk.tick!(p,x0,0.0); tt=ticktimes(tk.period,(0.0,1.0)); lg=Log(f!,p,[])
  tcb=TickCB(tk.tick!,p,tt,1,Vector{Float64}[],Int[],Int[])
  integ=init(ODEProblem(ODEFunction{true,SciMLBase.FullSpecialize}(lg),copy(x0),(0.0,1.0),nothing),alg;reltol=1e-3,abstol=1e-6,internalnorm=maxn,callback=DiscreteCallback(tcb,tcb;save_positions=(false,false)),tstops=tt,save_everystep=false,verbose=NOVERB)
  hits=0;anew=0;starts=0;inner=0;n=0;ordmax=0
  while integ.t<1.0-1e-9 
    t0=integ.t;u0=copy(integ.u);empty!(lg.calls);istick=any(abs(t0-q)<1e-12 for q in tt)
    held=copy(p.held); step!(integ); n+=1
    ev=any(c->c[1]==t0 && c[2]==u0 && c[3]==held,lg.calls)
    istick ? (hits+=1; anew+=ev) : (inner+=1; starts+=ev)
    istick && hasproperty(integ.cache,:order) && (ordmax=max(ordmax,integ.cache.order))
  end
  @printf "%-16s %6d %4d/%-4d %6d/%-5d %7d/%-6d %5d  misses(callback error if any)=0\n" string(nameof(typeof(alg))) n hits length(tt) anew hits starts inner ordmax
end
