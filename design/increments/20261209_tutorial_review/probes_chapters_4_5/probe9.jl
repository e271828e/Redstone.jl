const G = Ref((0.2,0.4,2.0,0.5))
include(joinpath(@__DIR__,"ex_param/src/RedstoneExamples.jl")); const E = RedstoneExamples
import Redstone: Simulation, Group, Relative, Absolute, trim!, init!, run!, step!, stage!, series, reads, get_output, override, set, at, combine, linearize, labeled
import Redstone.Library: DiscretePID, PID, Fn, AsPort
import ComponentArrays
using LinearAlgebra
const sol = trim!(Simulation(E.Longitudinal();h_max=1//100),E.level_flight()).solution
println("== 1. limiter in steady flight, t in [75,120], autopilot after the 50 m step")
for g in ((0.2,0.4,2.0,0.5),(0.3,0.8,2.0,0.5),(0.4,1.2,2.0,0.5),(0.4,1.2,2.5,0.5))
    G[]=g; s=Simulation(E.autopilot(sol);h_max=1//400,Δt_base=1//200); init!(s,override(E.cruise(sol),set(u=(h_ref=1050.0,)))); run!(s;t_end=120.0)
    c=series(s,reads(cmd=get_output("cascade",:δe),lim=get_output("actuators/δe_limiter"),act=get_output("actuators",:δe)))
    k=findall(i->c.t[i]>=75 && isinteger(round(200c.t[i];digits=6)),eachindex(c.t)); d=abs.(c.cmd[k[2:end]].-c.cmd[k[1:end-1]])
    println(g," ticks ",length(k)," |Δcmd|>0.005: ",count(>(0.005),d)," clipped (output≠command): ",count(i->abs(c.cmd[i]-c.lim[i])>1e-12,k)," = ",round(100count(i->abs(c.cmd[i]-c.lim[i])>1e-12,k)/length(k);digits=2),"%  largest Δ ",round(maximum(d);digits=5)," std Δ ",round(sqrt(sum(abs2,d)/length(d));digits=5)," actuator std ",round(sqrt(sum(abs2,c.act[k].-sum(c.act[k])/length(k))/length(k));digits=5))
end
println("== 2. pair on the base grid: no sample_times, Δt_base; gap at three periods")
hold(kq,iq,kθ,iθ;d=false,st=(;))=(C=d ? DiscretePID : PID; Group((; plant=E.Longitudinal(),θ_ctl=C(Kp=kθ,Ki=iθ),q_ctl=C(Kp=kq,Ki=iq),to_elevator=Fn{Float64}(-));
  input_wires=("θ_ref"=>"θ_ctl/r","δt"=>"plant/δt"),local_wires=("plant/θ"=>"θ_ctl/y","plant/q"=>"q_ctl/y","θ_ctl/u"=>"q_ctl/r","q_ctl/u"=>"to_elevator/u","to_elevator/y"=>"plant/δe"),sample_times=st))
ic(d)=combine(set(u=(θ_ref=sol.θ+0.05,δt=sol.δt)),at("plant",set(x=(θ=sol.θ,))),at("q_ctl",d ? set(s=(u_int=-sol.δe,)) : set(x=(u_int=-sol.δe,))))
fly(m,d;kw...)=(s=Simulation(m;h_max=1//200,kw...);init!(s,ic(d));run!(s;t_end=9.0);series(s,reads(θ=get_output("plant",:θ))).θ)
ol=labeled(linearize(Simulation(E.Longitudinal();h_max=1//100) |> s->(trim!(s,E.level_flight());s),E.longitudinal_taps())); S=[:V,:γ,:θ,:q]
A=Matrix(ol.A[S,S]); b=reshape(-Vector(ol.B[S,:δe]),4,1)
closed(A,B,C,Kp,Ki)=([A-B*Kp*C B; -Ki*C zeros(1,1)],[B*Kp; fill(Ki,1,1)])
function peak(g,T;τ,euler)
  (kq,iq,kθ,iθ)=g; e= euler ? T/2 : 0.0
  P,Q = τ==0 ? (A,b) : ([A 2b; zeros(1,4) fill(-2/τ,1,1)],[-b; fill(2/τ,1,1)]); n=size(P,1); c(i,n)=(v=zeros(1,n);v[i]=1;v)
  A1,B1=closed(P,Q,c(4,n),kq-iq*e,iq); A2,B2=closed(A1,B1,c(3,n+1),kθ-iθ*e,iθ)
  M=exp(A2*0.005); xs=-vec(A2\(B2*0.05)); x=zeros(n+2); m=0.0
  for _ in 1:1800; x=M*(x-xs)+xs; m=max(m,x[3]); end; m
end
for g in ((0.2,0.4,2.0,0.5),(0.4,1.2,2.0,0.5))
  c=fly(hold(g...),false); println(g)
  for T in (1//50,1//20,1//10)
    f=fly(hold(g...;d=true),true;Δt_base=T); p0=peak(g,0.0;τ=0,euler=false); t=Float64(T)
    println("  T=$T gap=",round(maximum(abs,f.-c);sigdigits=3)," peak rise: flights ",round(maximum(f)-maximum(c);sigdigits=3)," delay ",round(peak(g,t;τ=t/2,euler=false)-p0;sigdigits=3)," delay+Euler ",round(peak(g,t;τ=t/2,euler=true)-p0;sigdigits=3))
  end
  println("  base grid equals two Absolute(1//50): ", fly(hold(g...;d=true),true;Δt_base=1//50)==fly(hold(g...;d=true,st=(θ_ctl=Absolute(1//50),q_ctl=Absolute(1//50))),true))
end
try Simulation(hold(0.4,1.2,2.0,0.5;d=true);h_max=1//200) catch e; println(sprint(showerror,e)) end
println("== 3. isolate v: chapter 5's climb at Kθ=2.5, altitude PID with and without v = θ_meas")
m=E.sensor_multipliers
function casc(withv)
  pid(;k...)=DiscretePID(;k...,Tt=0.02); ex= withv ? (v=AsPort(),) : (;)
  Group((; h_ctl=pid(;Kp=0.01,Ki=0.001,u_min=-0.26,u_max=0.26,saturation=AsPort(),ex...),θ_ctl=pid(Kp=2.5,Ki=0.5,u_min=-0.5,u_max=0.5,saturation=AsPort()),q_ctl=pid(Kp=0.4,Ki=1.2,u_min=-0.5,u_max=0.5),V_ctl=pid(Kp=0.2,Ki=0.05,u_min=0.0,u_max=1.0),to_elevator=Fn{Float64}(-));
  input_wires=("h_ref"=>"h_ctl/r","h_meas"=>"h_ctl/y","θ_meas"=>(withv ? ("θ_ctl/y","h_ctl/v") : "θ_ctl/y"),"q_meas"=>"q_ctl/y","V_ref"=>"V_ctl/r","V_meas"=>"V_ctl/y"),
  local_wires=("h_ctl/u"=>"θ_ctl/r","θ_ctl/u"=>"q_ctl/r","q_ctl/u"=>"to_elevator/u","θ_ctl/saturated"=>"h_ctl/saturation","q_ctl/saturated"=>"θ_ctl/saturation"),output_wires=("to_elevator/y"=>"δe","V_ctl/u"=>"δt"),
  sample_times=(h_ctl=Relative(m.air_data),θ_ctl=Relative(m.ins),q_ctl=Relative(m.imu),V_ctl=Relative(m.air_data)))
end
for w in (false,true)
  root=Group((; plant=E.Longitudinal(),sensing=E.sensing(),cascade=casc(w),actuators=E.actuators(sol));input_wires=("h_ref"=>"cascade/h_ref","V_ref"=>"cascade/V_ref"),local_wires=(E.feedback_wires()...,"cascade/δe"=>"actuators/δe_cmd","cascade/δt"=>"actuators/δt_cmd"))
  s=Simulation(root;h_max=1//400,Δt_base=1//200);init!(s,override(E.cruise(sol),set(u=(h_ref=1050.0,))));run!(s;t_end=60.0)
  println("  v wired: $w  airspeed excursion ",round(maximum(abs,series(s,reads(V=get_output("plant",:V))).V.-50);digits=2))
end
