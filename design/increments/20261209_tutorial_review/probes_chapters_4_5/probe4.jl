import Redstone: Simulation, trim!, set, init!, run!, series, reads, get_output, get_state, get_input, at, combine, override, linearize, taps, Group, Relative
import Redstone.Library: DiscretePID, AsPort, Fn
import RedstoneExamples as E
using LinearAlgebra
sim = Simulation(E.Longitudinal(); h_max=1//100)
sol = trim!(sim, E.level_flight()).solution
lin = linearize(sim, taps(x=get_state("",(:V,:γ,:θ,:q,:h)), u=get_input("",(:δe,:δt)), y=get_output("",(:V,:γ,:θ,:q,:h))))
A,B=Matrix(lin.A),Matrix(lin.B)
Ap=zeros(7,7); Ap[1:5,1:5]=A; Ap[1:5,6]=B[:,1]; Ap[1:5,7]=B[:,2]; Ap[6,6]=-20; Ap[7,7]=-2
Bp=zeros(7,2); Bp[6,1]=-20; Bp[7,2]=2
cl(A,b,c,Kp,Ki)=([A-Kp*b*c b; -Ki*c zeros(1,1)], [Kp*b; fill(Ki,1,1)])
e(i,m)=(v=zeros(1,m); v[i]=1; v)
ω=exp10.(range(-2,2;length=20001))
function cross(A,b,c,Kp,Ki)
    L(s)=(Kp+Ki/s)*(c*((s*I-A)\b))[1]
    mag=[abs(L(im*w)) for w in ω]
    [(round(ω[i];digits=2), round(mod(rad2deg(angle(L(im*ω[i])))+360,360)-180;digits=0)) for i in 2:length(ω) if (mag[i-1]>=1)!=(mag[i]>=1)]
end
function design(kq,iq,kθ,iθ,kh,ih; kv=0.2,iv=0.05)
    A1,_=cl(Ap,Bp[:,2:2],e(1,7),kv,iv); be=[Bp[:,1:1];zeros(1,1)]
    cq=cross(A1,be,e(4,8),kq,iq); A2,B2=cl(A1,be,e(4,8),kq,iq)
    cθ=cross(A2,B2,e(3,9),kθ,iθ); A3,B3=cl(A2,B2,e(3,9),kθ,iθ)
    ch=cross(A3,B3,e(5,10),kh,ih); A4,_=cl(A3,B3,e(5,10),kh,ih)
    λ=eigvals(A4); osc=[(ζ=round(-real(s)/abs(s);digits=2),T=round(2π/imag(s);digits=1)) for s in λ if imag(s)>1e-6]
    (;cq,cθ,ch,osc)
end
m=E.sensor_multipliers
function casc(kq,iq,kθ,iθ,kh,ih)
  pid(;g...)=DiscretePID(;g...,Tt=0.02)
  Group((; h_ctl=pid(Kp=kh,Ki=ih,u_min=-0.26,u_max=0.26,saturation=AsPort()), θ_ctl=pid(Kp=kθ,Ki=iθ,u_min=-0.5,u_max=0.5,saturation=AsPort()),
    q_ctl=pid(Kp=kq,Ki=iq,u_min=-0.5,u_max=0.5), V_ctl=pid(Kp=0.2,Ki=0.05,u_min=0.0,u_max=1.0), to_elevator=Fn{Float64}(-));
   input_wires=("h_ref"=>"h_ctl/r","h_meas"=>"h_ctl/y","θ_meas"=>"θ_ctl/y","q_meas"=>"q_ctl/y","V_ref"=>"V_ctl/r","V_meas"=>"V_ctl/y"),
   local_wires=("h_ctl/u"=>"θ_ctl/r","θ_ctl/u"=>"q_ctl/r","q_ctl/u"=>"to_elevator/u","θ_ctl/saturated"=>"h_ctl/saturation","q_ctl/saturated"=>"θ_ctl/saturation"),
   output_wires=("to_elevator/y"=>"δe","V_ctl/u"=>"δt"),
   sample_times=(h_ctl=Relative(m.air_data),θ_ctl=Relative(m.ins),q_ctl=Relative(m.imu),V_ctl=Relative(m.air_data)))
end
function climb(g...)
  root=Group((; plant=E.Longitudinal(), sensing=E.sensing(), cascade=casc(g...), actuators=E.actuators(sol)); input_wires=("h_ref"=>"cascade/h_ref","V_ref"=>"cascade/V_ref"),
   local_wires=(E.feedback_wires()...,"cascade/δe"=>"actuators/δe_cmd","cascade/δt"=>"actuators/δt_cmd"))
  s=Simulation(root;h_max=1//400,Δt_base=1//200); init!(s, override(E.cruise(sol), set(u=(h_ref=1050.0,)))); run!(s;t_end=120.0)
  c=series(s, reads(h=get_output("plant",:h),V=get_output("plant",:V),δe=get_output("cascade",:δe)))
  run_max=accumulate(max,c.h); i1=findlast(h->abs(h-1050)>1,c.h); late=c.t.>=75
  (peak=maximum(c.h), within1=c.t[i1], backslide=maximum((run_max.-c.h)[c.t.<30]), V_exc=maximum(abs,c.V.-50), late=maximum(abs,c.h[late].-1050), δe_jitter=maximum(abs,diff(c.δe[late])))
end

for g in ((0.2,0.4,2.0,0.5,0.01,0.001),(0.3,0.8,2.0,0.5,0.01,0.001),(0.4,0.8,2.0,0.5,0.01,0.001),(0.4,1.2,2.0,0.5,0.01,0.001),(0.4,1.2,2.5,0.5,0.01,0.001))
    println(g); println("   ", design(g...)); println("   ", climb(g...))
end
