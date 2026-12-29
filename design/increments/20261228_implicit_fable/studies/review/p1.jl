using Redstone, StaticArrays, LinearAlgebra, ForwardDiff
root = pkgdir(Redstone)
using Test
include(joinpath(root,"test","imports.jl")); include(joinpath(root,"test","utils.jl")); include(joinpath(root,"test","fixtures.jl"))
# mixed leaves, struct ports, Float32, enum, nested; hybrid root inputs
@enum Gear UP DOWN
struct Mixed{T}; a::T; b::Float64; c::SVector{2,T}; n::Int; f::Float32; g::Gear; end
struct DSrc <: AbstractComponent end
Redstone.s_init(::DSrc) = (n=1,)
Redstone.y_types(::DSrc) = (m = @NamedTuple{a::Float64,v::SVector{2,Float64},k::Int,f::Float32,g::Gear}, w = SMatrix{2,2,Float64,4})
Redstone.y_state(::DSrc,(;s)) = (m=(a=0.1s.n, v=SVector(0.2s.n,-0.3s.n), k=s.n, f=Float32(0.5s.n), g=isodd(s.n) ? UP : DOWN), w=SMatrix{2,2}(1.0s.n,2.0,3.0,4.0s.n))
Redstone.s_update(::DSrc,(;s)) = (n=mod(s.n,3)+1,)
struct Cont <: AbstractComponent end
Redstone.x_init(::Cont) = (p=1.0, v=SVector(0.5,0.25), M=SMatrix{2,2}(0.1,0.2,0.3,0.4), q=0.7)
Redstone.m_init(::Cont) = (g=UP, k=(3,2.0), f=1f0)
Redstone.u_types(::Cont) = (m = @NamedTuple{a::Float64,v::SVector{2,Float64},k::Int,f::Float32,g::Gear}, w = SMatrix{2,2,Float64,4}, r = SVector{2,Float64}, pr = @NamedTuple{s::Float64,on::Bool})
Redstone.y_types(::Cont) = (y=Float64, z=SVector{2,Float64})
Redstone.y_state(::Cont,(;x)) = (y=x.p^2, z=x.v .* x.p)
function Redstone.x_deriv(::Cont,(;x,m,u,y,t))
    k = (m.g===UP ? 1.0 : 2.0)*m.k[1]*m.f + m.k[2]
    d = u.pr.on ? u.pr.s : 0.3
    (p = -k*x.p - x.p*u.m.a + 0.1*u.m.k*x.v[1]+sin(t)*x.q, v = 0.2*u.w*x.v .- u.m.v.*x.p .- 10x.v .+ u.r.*y.y, M = -u.m.f*x.M .- d*sin.(x.M).*x.p, q=(u.m.g===UP ? -1.0 : -2.0)*x.q*y.z[1])
end
gg(::Cont,(;x,t)) = sin(20t)
hh(::Cont,(;m)) = (m=(g=m.g===UP ? DOWN : UP,k=(mod(m.k[1],4)+1,mod(m.k[2]*1.1,3.0)),f=mod(m.f,2f0)+0.25f0),)
Redstone.state_events(::Cont) = (e=StateEvent(gg,hh;localized=true),)
struct Rd <: AbstractComponent end
Redstone.s_init(::Rd)=(a=0.0,); Redstone.u_types(::Rd)=(r=SVector{2,Float64},); Redstone.s_update(::Rd,(;u))=(a=u.r[1],)
rig = Group((;c=Cont(),d=DSrc(),e=Rd()); input_wires=("r"=>("c/r","e/r"),"pr"=>"c/pr"), local_wires=("d/m"=>"c/m","d/w"=>"c/w"))
sim = Simulation(rig; h_max=1//20, Δt_base=1//10, algorithm=Rodas5P())
init!(sim, set(u=(r=SVector(0.4,0.5), pr=(s=0.9,on=false))))
display(sim); println(); 
tp = Redstone.taps(x=(p=get_state("c","p"),v1=get_state("c","v[1]"),v2=get_state("c","v[2]"),m1=get_state("c","M[1]"),m2=get_state("c","M[2]"),m3=get_state("c","M[3]"),m4=get_state("c","M[4]"),z=get_state("c",:q)))
bad=0; n=0
for k in 1:200
    k==50 && stage!(sim,"pr"=>(s=2.0,on=true)); k==80 && stage!(sim,"r"=>SVector(1.0,-2.0))
    step!(sim)
    J = copy(state_jacobian!(sim.model.stepper.jacobian, sim.model.executor)); A = linearize(sim,tp).A
    global n+=1; J==A || (global bad+=1; bad<3 && display(J-A))
end
println("mixed: steps $n bad $bad modes ", modes(sim,"c"), " t ", latest(sim).t)
d = descriptor(sim.model.deployment); println(typeof(d)); 
println(sprint(show, MIME"text/plain"(), sim.model.deployment)[1:200])
