include("pre.jl")
import JSON
rig=Group((; src = Source(sin), hold = Freeze{Float64}(), lag = FirstOrderLag(; τ = 1.0)); local_wires = ("src/y" => "hold/u", "hold/y" => "lag/u"))
d=Deployment(rig;h_max=1,algorithm=Rodas5P()); show(stdout,MIME"text/plain"(),d); println()
j=JSON.json(descriptor(d).deployment.warnings); println(j)
println(d==Deployment(rig.children===nothing ? rig : rig;h_max=1,algorithm=Rodas5P()))
struct Lag3{F}<:AbstractComponent; f::F; end
Redstone.x_init(::Lag3)=1.0; Redstone.u_types(::Lag3)=Float64; Redstone.y_types(::Lag3)=Float64; Redstone.y_state(::Lag3,(;x))=x
Redstone.x_deriv(c::Lag3,(;x,u,t))= -1e4*(x-cos(t)-c.f(u,t))
r=Group((;c=Lag3((u,t)->sqrt(u))); input_wires=("u"=>"c/u",))
for a in (BS3(reltol=1e-6,abstol=1e-9),DP5(reltol=1e-6,abstol=1e-9)); q=go(r,a,1.0;h_max=1,cond=set(u=(u=0.0,))); println(a," att ",q.att); end
s=Simulation(r;h_max=1); init!(s,set(u=(u=0.0,))); println("linearize A with u=0: ",linearize(s,Redstone.taps(x=(x=get_state("c",:x),))).A)
r2=Group((;c=Lag3((u,t)->sqrt(max(t-2,0.0)))); input_wires=("u"=>"c/u",)); s=Simulation(r2;h_max=1); init!(s,set(u=(u=0.0,))); println("linearize A, clock: ",linearize(s,Redstone.taps(x=(x=get_state("c",:x),))).A)
# finite coupled partials lost with it: a 3-state row
