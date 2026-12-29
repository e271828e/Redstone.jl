using Redstone, ForwardDiff, StaticArrays, LinearAlgebra
import Redstone: Model, Group, init!, step!, set, Rodas5P, AbstractComponent, x_init, x_deriv, y_state, y_types, u_types, _evaluate_jacobian!, evaluate!, linearize, taps, Library
struct Node <: AbstractComponent; k::Float64; end
Redstone.x_init(::Node)=300.0; Redstone.u_types(::Node)=(l=Float64,r=Float64); Redstone.y_types(::Node)=(T=Float64,); Redstone.y_state(::Node,(;x))=(T=x,); Redstone.x_deriv(c::Node,(;x,u))=c.k*(u.l-2x+u.r)-1e-8*x^4+sin(x)
chain(n)=(names=[Symbol("n",i) for i in 1:n]; Group(NamedTuple{(names...,:src)}((ntuple(_->Node(2000.0),n)...,Library.Constant(350.0))); local_wires=vcat(["src/y"=>"n1/l","src/y"=>"n$n/r"],[i<n ? ["n$i/T"=>"n$(i+1)/l","n$(i+1)/T"=>"n$i/r"] : Pair{String,String}[] for i in 1:n]...)))
struct Veh <: AbstractComponent end
Redstone.x_init(::Veh)=(r=SVector(1.0,2,3),v=SVector(10.0,1,2),q=SVector(1.0,0,0,0),ω=SVector(.1,.2,.3)); Redstone.y_types(::Veh)=(V=Float64,); Redstone.y_state(::Veh,(;x))=(V=norm(x.v),)
Redstone.x_deriv(::Veh,(;x,y,t))=(α=atan(x.v[3],x.v[1]); F=SVector(-.02y.V^2,sin(t)*x.v[2],-5α*y.V); q=x.q; w=x.ω; (r=x.v+cross(w,x.r),v=F-cross(w,x.v),q=0.5SVector(-q[2]*w[1]-q[3]*w[2]-q[4]*w[3],q[1]*w[1]+q[3]*w[3]-q[4]*w[2],q[1]*w[2]-q[2]*w[3]+q[4]*w[1],q[1]*w[3]+q[2]*w[2]-q[3]*w[1]),ω=-0.1w-cross(w,w.*SVector(1.0,2,3))+SVector(α,0.0,0.0)))
for (n,r) in ("vehicle, 13 states"=>Group((v=Veh(),)),"chain 40"=>chain(40))
    m=Model(r;h_max=1,algorithm=Rodas5P());init!(m);J=m.stepper.jacobian
    f()=for _ in 1:2000;_evaluate_jacobian!(J,m);end; f(); t=minimum(@elapsed(f()) for _ in 1:15)/2000
    println(rpad(n,20)," Jacobian ",round(1e6t;digits=3)," us   nansafe ",ForwardDiff.NANSAFE_MODE_ENABLED)
end
d=ForwardDiff.Dual{Nothing}.(SVector(0.0,0.0),(1.0,0.0),(0.0,1.0)); println("norm at 0: ",norm(d),"  sqrt ",sqrt(d[1]^2+d[2]^2))
