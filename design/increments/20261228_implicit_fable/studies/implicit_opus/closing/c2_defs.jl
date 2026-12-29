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
