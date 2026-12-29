# global error with pinned nonlinear couplings; and p-order in BigFloat-ish / Float64 large steps
using Redstone, StaticArrays, ForwardDiff, LinearAlgebra
import Redstone: Simulation, Group, init!, run!, state, Rodas5P, DP5, RK4, AbstractComponent, x_init, x_deriv, y_state, y_types, u_types, y_feedthrough, series, reads, latest, Pinned, Library
# Van der Pol-like oscillator whose nonlinear damping, or everything, goes through a pinned wire
struct Osc{K} <: AbstractComponent; μ::Float64; end
Redstone.x_init(::Osc)=(p=2.0,v=0.0); Redstone.u_types(::Osc)=(d=Float64,); Redstone.y_types(::Osc)=(p=Float64,v=Float64); Redstone.y_state(::Osc,(;x))=(p=x.p,v=x.v)
Redstone.x_deriv(c::Osc,(;x,u,t))=(p=x.v, v=u.d-x.p+0.5cos(1.3t))
struct Damp <: AbstractComponent; μ::Float64; end
Redstone.x_init(::Damp)=nothing; Redstone.u_types(::Damp)=(p=Float64,v=Float64); Redstone.y_types(::Damp)=(d=Float64,); Redstone.y_feedthrough(c::Damp,(;u))=(d=c.μ*(1-u.p^2)*u.v,)
sys(μ,pin)=Group((o=Osc{1}(μ),d=Damp(μ),h=pin ? Library.Freeze{Float64}() : Library.Fn{Float64}(identity)); local_wires=("o/p"=>"d/p","o/v"=>"d/v","d/d"=>"h/u","h/y"=>"o/d"))
vec_(s)=collect(state(s,"o"))
for μ in (1.0,5.0,100.0)
    T=μ==100.0 ? 5.0 : 20.0
    go(alg,pin)=(s=Simulation(sys(μ,pin);h_max=1,algorithm=alg);init!(s);run!(s;t_end=T);s)
    ref=vec_(go(Rodas5P(reltol=1e-12,abstol=1e-13),false)); r2=vec_(go(DP5(reltol=1e-12,abstol=1e-13),false)); println("μ=$μ  reference gap ", maximum(abs,ref-r2), "  ref ", ref)
    for (rt,at) in ((1e-3,1e-6),(1e-6,1e-9),(1e-8,1e-11)), (n,alg,pin) in (("Rodas5P exact",Rodas5P(reltol=rt,abstol=at),false),("Rodas5P pinned",Rodas5P(reltol=rt,abstol=at),true),("DP5",DP5(reltol=rt,abstol=at),false))
        s=go(alg,pin); println("  rtol $rt  ",rpad(n,15)," error ",round.(abs.(vec_(s)-ref);sigdigits=2),"  steps ",latest(s).boundary)
    end
end
