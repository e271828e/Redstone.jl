using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
root = pkgdir(Redstone); println(root)
include(joinpath(root,"test","imports.jl")); include(joinpath(root,"test","fixtures.jl"))
struct Kk <: AbstractComponent; rate::Float64; end
Redstone.x_init(::Kk) = SVector(1.0,1.0)
Redstone.m_init(::Kk) = (count=0,)
Redstone.u_types(::Kk) = Float64
Redstone.y_types(::Kk) = (slow=Float64,fast=Float64)
Redstone.y_state(::Kk,(;x)) = (slow=x[1],fast=x[2])
Redstone.x_deriv(c::Kk,(;x,u,t)) = SVector(x[2]-x[1]+sin(3t), -c.rate*(x[2]+0.1x[2]^3-1.1-u))
gd(::Kk,(;x)) = x[2]-1.02
hd(::Kk,(;m)) = (m=(count=m.count+1,),)
Redstone.state_events(::Kk) = (over=StateEvent(gd,hd;localized=true),)
struct Alt <: AbstractComponent; end
Redstone.s_init(::Alt)=(up=true,); Redstone.y_types(::Alt)=Float64
Redstone.y_state(::Alt,(;s)) = s.up ? 0.05 : -0.05
Redstone.s_update(::Alt,(;s)) = (up=!s.up,)
struct NoState <: AbstractComponent end
function digest(alg, T; kw...)
    m = Model(Group((;c=Kk(200.0),b=Alt()); local_wires=("b/y"=>"c/u",)), T; Δt_base=1//10, algorithm=alg, kw...)
    init!(m); h = UInt(0); n=0
    while m.executor.clock.t < 2.0
        step!(m; land_at = 1.2345); n+=1
        h = hash((ForwardDiff.value(m.executor.clock.t), ForwardDiff.value.(m.executor.xbuf)), h)
        T===Float64 && (h = hash(modes(m,"c").count,h))
    end
    (n, h)
end
for alg in (RK4(),Heun(),BS3(),DP5(),BS3(reltol=1e-7,abstol=1e-10),DP5(reltol=1e-9,abstol=1e-12)), T in (Float64, Redstone.ServiceDual)
    println(alg, " ", T===Float64, " ", digest(alg,T; h_max=(Redstone.proposes(alg) ? 1//10 : 1//200)))
end
