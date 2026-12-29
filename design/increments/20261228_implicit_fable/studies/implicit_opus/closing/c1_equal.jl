# Rows lost where states stand equal, tight tolerances with a persistent lost row, extremes.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra
import Redstone: Simulation, Model, init!, run!, state, Rodas5P, DP5, AbstractComponent, latest
struct V{N,F} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V)=c.x0; Redstone.y_types(::V)=(a=Float64,); Redstone.y_state(::V,(;x))=(a=x[1],)
Redstone.x_deriv(c::V,(;x,t))=c.f(t,x)
q(Δ)=sign(Δ)*sqrt(abs(Δ))
function go(name,f,x0,algs...;T=2.0)
    for A in algs
        s=Simulation(V(f,x0);h_max=1,algorithm=A)
        try
            init!(s); el=@elapsed run!(s;t_end=T)
            j= A isa Rodas5P ? s.model.stepper.jacobian : nothing
            println(rpad(name,34),rpad(string(nameof(typeof(A))," ",A.reltol),16),"steps ",lpad(latest(s).boundary,7), "  x ",state(s,"")[1:min(2,end)], j===nothing ? "" : "  lost $(j.lost) J1 $(j.by_state[1,:])")
        catch e; println(rpad(name,34),"THROWS ",first(sprint(showerror,e),200)); end
    end
end
R(r)=Rodas5P(reltol=r,abstol=r/1000); D(r)=DP5(reltol=r,abstol=r/1000)
λ=1e5
tank=(t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*norm(SVector(x[2]-x[3],0*x[2])), -x[2], -x[3])
go("norm(x2-x3), x2==x3",tank,SVector(1.0,1,1),R(1e-3),D(1e-3))
two=(t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*sqrt((x[2]-x[3])^2), -x[2], -x[3])
go("sqrt((x2-x3)^2), equal at 1",two,SVector(1.0,1,1),R(1e-3),D(1e-3))
go("sqrt((x2-x3)^2), unequal",two,SVector(1.0,1,1.1),R(1e-3))
# two volumes at equal pressure joined by an orifice, each with a fast actuator
hyd=(t,x)->(f=q(x[1]-x[2]); SVector(1e4*(1+sin(t)-x[1])-f, 1e4*(1+sin(t)-x[2])+f))
go("orifice between equal pressures",hyd,SVector(1.0,1),R(1e-3),D(1e-3))
println("-- persistent lost row, time varying, tight")
for r in (1e-3,1e-6,1e-8,1e-10)
  for (n,λ2) in (("λ=1",1.0),("λ=1e4",1e4))
    f0=(t,x)->SVector(-λ2*(x[1]-cos(3t))+x[1]*sin(t), -x[2])
    f1=(t,x)->SVector(-λ2*(x[1]-cos(3t))+x[1]*sin(t)+0.1sqrt(x[2]^2), -x[2])
    go("$n smooth",f0,SVector(1.0,0),R(r))
    go("$n sqrt",f1,SVector(1.0,0),R(r),(λ2==1 ? (D(r),) : ())...)
  end
end
