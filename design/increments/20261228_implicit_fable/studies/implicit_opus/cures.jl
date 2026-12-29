using Redstone, ForwardDiff, StaticArrays, LinearAlgebra
import Redstone: Simulation, init!, run!, state, Rodas5P, DP5, AbstractComponent, x_init, x_deriv, y_state, y_types, series, reads, latest
const NF=Ref(0); const ND=Ref(0)
struct V{N,F} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V)=c.x0; Redstone.y_types(::V)=(a=Float64,); Redstone.y_state(::V,(;x))=(a=x[1],)
Redstone.x_deriv(c::V,(;x,t))=((eltype(x)===Float64 ? NF : ND)[]+=1; c.f(t,x))
λ=1e5
planar(s) = s==0 ? ((t,x)->SVector(-λ*(x[1]-cos(t)), -x[2], -x[3])) : ((t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*sqrt(x[2]^2+x[3]^2), -x[2], -x[3]))
planarn = (t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*norm(SVector(x[2],x[3])), -x[2], -x[3])
tail(x,::Val{N}) where N = ntuple(i->-0.1i*x[i+3]+0.1x[1],Val(N))
big(s) = (t,x)->vcat(planar(s)(t,x), SVector(tail(x,Val(40))))
# fast actuator and stiff contact beside a speed norm, from rest, driven after 0.5 s in x alone (y stays 0)
vehicle = (t,x)->(V=sqrt(x[1]^2+x[2]^2); SVector(x[3]-0.1V*x[1]-0.2x[1], -0.1V*x[2]-0.2x[2], 1e4*((t>0.5)*5.0-x[3]-0.01V)))
# a rate that is itself infinitely steep at rest: tank outflow sqrt(level), level fed after 0.5 s
tank = (t,x)->SVector((t>0.5)*1.0-sqrt(abs(x[1])), 1e4*(sqrt(abs(x[1]))-x[2]))
domain = (t,x)->SVector(-1e4*(x[1]-sqrt(1-x[2])), 0.0*x[2])      # sqrt(1-x) held at x = 1
cases = ("planar, no sqrt"=>V(planar(0),SVector(1.0,0,0)), "planar, norm"=>V(planarn,SVector(1.0,0,0)), "planar, sqrt"=>V(planar(1),SVector(1.0,0,0)), "43 states, no sqrt"=>V(big(0),SVector(1.0,zeros(42)...)), "43 states, sqrt"=>V(big(1),SVector(1.0,zeros(42)...)),
  "vehicle at rest"=>V(vehicle,SVector(0.0,0,0)), "tank"=>V(tank,SVector(0.0,0.0)), "domain edge"=>V(domain,SVector(1.0,1.0)), "sqrt of time"=>V((t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*sqrt(t)*x[2],-x[2],-x[3]),SVector(1.0,1.0,0)), "both edges"=>V((t,x)->SVector(-1e4*(x[1]-sqrt(1-x[2])-sqrt(x[3])), 0.0, 0.0),SVector(1.0,1.0,0.0)))
println("== ", ARGS[1], "  nansafe=", ForwardDiff.NANSAFE_MODE_ENABLED)
for (n,c) in cases, A in (Rodas5P(), Rodas5P(reltol=1e-6,abstol=1e-9), DP5())
    A isa DP5 && ARGS[1]!="base" && continue
    s=Simulation(c; h_max=1, algorithm=A)
    try
        init!(s); run!(s; t_end=2.0); init!(s); NF[]=ND[]=0; el=@elapsed run!(s; t_end=2.0)
        println(rpad(n,20), rpad(string(nameof(typeof(A))," ",A.reltol),16), "steps ", lpad(latest(s).boundary,6), "  evals ", lpad(NF[],7), "  dual ", lpad(ND[],6), "  ", rpad(round(1e3el;digits=3),8), "ms  x ", state(s,"")[1:2])
    catch e; println(rpad(n,20), "THROWS ", first(sprint(showerror,e),200)); end
end
