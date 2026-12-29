using Redstone, ForwardDiff, StaticArrays
import Redstone: Model, Simulation, Group, Absolute, StateEvent, init!, step!, run!, set, state, modes, signal, stage!, checkpoint, restore!, trace, replay!, Rodas5P, DP5, BS3, RK4, AbstractComponent,
  x_init, m_init, u_types, x_deriv, y_state, y_types, state_events, series, status_series, reads, get_output, latest, Library, StepError
using Redstone: Pinned
struct Motor <: AbstractComponent; L::Float64; end
Redstone.x_init(::Motor) = (i=0.0, w1=0.0, th=0.0, w2=0.0)
Redstone.m_init(::Motor) = (count=0,)
Redstone.u_types(::Motor) = (V=Float64,)
Redstone.y_types(::Motor) = (w=Float64, i=Float64)
Redstone.y_state(::Motor, (; x)) = (w=x.w2, i=x.i)
function Redstone.x_deriv(c::Motor, (; x, u))
    Tsh = 50x.th + 0.01(x.w1-x.w2)
    (i=(u.V-0.5x.i-0.05x.w1)/c.L, w1=(0.05x.i-Tsh-0.02tanh(x.w1/0.01))/1e-4, th=x.w1-x.w2, w2=(Tsh-1e-3x.w2)/1e-2)
end
Redstone.state_events(::Motor) = (up = StateEvent((c,(;x))->x.w2-5.0, (c,(;m))->(m=(count=m.count+1,),); localized=true),)
loop(; freeze=false) = freeze ? Group((ref=Library.Step(t_step=0.3, after=10.0), pid=Library.DiscretePID(Kp=0.5,Ki=5.0,Tt=0.1,u_min=-24.0,u_max=24.0), hold=Library.Freeze{Float64}(), lag=Library.FirstOrderLag(τ=1e-4), m=Motor(2e-5));
    local_wires=("ref/y"=>"pid/r","m/w"=>"pid/y","pid/u"=>"lag/u","lag/y"=>"hold/u","hold/y"=>"m/V"), sample_times=(pid=Absolute(1//50),)) :
  Group((ref=Library.Step(t_step=0.3, after=10.0), pid=Library.DiscretePID(Kp=0.5,Ki=5.0,Tt=0.1,u_min=-24.0,u_max=24.0), sum=Library.SumJunction{Float64,2}(), m=Motor(2e-5));
    local_wires=("ref/y"=>"pid/r","m/w"=>"pid/y","pid/u"=>"sum/in1","sum/y"=>"m/V"), input_wires=("dist"=>"sum/in2",), sample_times=(pid=Absolute(1//50),))
rate(s) = length(series(s, reads(w=get_output("m",:w))).t)
function go(alg; freeze=false, h_max=1, t_end=2.0)
    s = Simulation(loop(; freeze); h_max, algorithm=alg); init!(s, freeze ? set() : set(u=(dist=0.0,))); run!(s; t_end); s
end
r = go(RK4(); h_max=1//100_000); ref = collect(state(r,"m")); println("RK4 ref ", ref, " count ", modes(r,"m"))
for tol in (1e-3,1e-5,1e-7), A in (Rodas5P, BS3, DP5)
    s = go(A(reltol=tol, abstol=tol*1e-3)); println(rpad(string(A),10), tol, " err ", round.(abs.(collect(state(s,"m")).-ref); sigdigits=2), " boundaries ", rate(s), " count ", modes(s,"m").count, " alloc diag ", length(s.model.stepper isa Any ? "" : ""))
end
r = go(RK4(); freeze=true, h_max=1//100_000); ref = collect(state(r,"m"))
for tol in (1e-3,1e-5,1e-7); s = go(Rodas5P(reltol=tol,abstol=tol*1e-3); freeze=true); println("frozen wire ", tol, " err ", maximum(abs.(collect(state(s,"m")).-ref)./abs.(ref)), " boundaries ", rate(s)); end
# checkpoint, restore, replay
s = Simulation(loop(); h_max=1, algorithm=Rodas5P(reltol=1e-6,abstol=1e-9)); init!(s, set(u=(dist=0.0,))); step!(s; t_until=0.713); cp=checkpoint(s); stage!(s,"dist"=>3.0); step!(s; t_until=1.3); a=state(s,"m")
s2 = Simulation(loop(); h_max=1, algorithm=Rodas5P(reltol=1e-6,abstol=1e-9)); restore!(s2, cp); stage!(s2,"dist"=>3.0); step!(s2; t_until=1.3); println("restore ", state(s2,"m")===a)
s3 = Simulation(loop(); h_max=1, algorithm=Rodas5P(reltol=1e-6,abstol=1e-9)); replay!(s3, trace(s)); run!(s3); println("replay ", state(s3,"m")===a)
# a partial that is not finite, at rest and leaving it
struct Drag <: AbstractComponent; F::Float64; end
Redstone.x_init(::Drag) = (v=SVector(0.0,0.0), f=0.0)
Redstone.y_types(::Drag) = (v=Float64,); Redstone.y_state(::Drag,(;x)) = (v=x.v[1],)
Redstone.x_deriv(c::Drag,(;x,t)) = (V=sqrt(x.v[1]^2+x.v[2]^2); (v=SVector(x.f,0.0)-0.1V*x.v-0.2x.v/sqrt(sqrt(1e-9+V)), f=1e4*(c.F*(t>0.5)-x.f)))
for F in (0.0, 5.0)
    s = Simulation(Drag(F); h_max=1, algorithm=Rodas5P()); init!(s); run!(s; t_end=3.0); r=Simulation(Drag(F); h_max=1//20000); init!(r); run!(r; t_end=3.0)
    println("drag F=$F ", state(s,""), " ref ", state(r,""), " boundaries ", length(series(s, reads(v=get_output("",:v))).t), " floor ", latest(s).boundary)
end
# a throw that only the seeded pass meets
struct Fussy <: AbstractComponent end
Redstone.x_init(::Fussy)=1.0; Redstone.y_types(::Fussy)=Float64; Redstone.y_state(::Fussy,(;x))=x
Redstone.x_deriv(::Fussy,(;x,t)) = (x isa ForwardDiff.Dual && t > 0.2 && error("no derivative here"); -x)
s = Simulation(Group((a=Fussy(),)); h_max=1//10, algorithm=Rodas5P()); init!(s)
try run!(s; t_end=1.0) catch e; println(e.cursor); println(first(split(sprint(showerror,e),"\nStack"),1)) end
