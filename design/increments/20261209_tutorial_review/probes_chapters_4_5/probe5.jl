import Redstone: Simulation, trim!, set, init!, run!, series, reads, get_output, get_state, get_input, at, combine, linearize, labeled, taps, Group, Absolute
import Redstone.Library: PID, DiscretePID, Fn
import RedstoneExamples as E
import ComponentArrays
using LinearAlgebra
sim = Simulation(E.Longitudinal(); h_max=1//100)
sol = trim!(sim, E.level_flight()).solution
ol = labeled(linearize(sim, E.longitudinal_taps())); S=[:V,:γ,:θ,:q]
A=Matrix(ol.A[S,S]); b=reshape(-Vector(ol.B[S,:δe]),4,1)
osc(M)=[(ω=round(abs(s);digits=2),ζ=round(-real(s)/abs(s);digits=3)) for s in eigvals(M) if imag(s)>1e-9]
re(M)=round.(sort([real(s) for s in eigvals(M) if abs(imag(s))<=1e-9]);digits=4)
# plant (A,B,C) strictly proper, controller (Ac,Bc,Cc,Dc) on e = r - y: u = Cc z + Dc e
function closed(P,K)
    A,B,C=P; Ac,Bc,Cc,Dc=K
    ([A-B*Dc*C B*Cc; -Bc*C Ac], [B*Dc; Bc])
end
pi_ss(Kp,Ki)=(zeros(1,1), fill(Ki,1,1), ones(1,1), fill(Kp,1,1))
cq=[0. 0 0 1]; cθ=[0. 0 1 0]
ω=exp10.(range(-2,2;length=40001))
function cross(L); mag=[abs(L(im*w)) for w in ω]; [(ω=round(ω[i];digits=2), pm=round(mod(rad2deg(angle(L(im*ω[i])))+360,360)-180;digits=1), delay_ms=round(1000*deg2rad(mod(rad2deg(angle(L(im*ω[i])))+360,360)-180)/ω[i];digits=1)) for i in 2:length(ω) if (mag[i-1]>=1)!=(mag[i]>=1)]; end
println("bare: ",osc(A)," ",re(A))
hold(kq,iq,kθ,iθ; T=nothing) = Group((; plant=E.Longitudinal(), θ_ctl= T===nothing ? PID(Kp=kθ,Ki=iθ) : DiscretePID(Kp=kθ,Ki=iθ), q_ctl= T===nothing ? PID(Kp=kq,Ki=iq) : DiscretePID(Kp=kq,Ki=iq), to_elevator=Fn{Float64}(-));
   input_wires=("θ_ref"=>"θ_ctl/r","δt"=>"plant/δt"),
   local_wires=("plant/θ"=>"θ_ctl/y","plant/q"=>"q_ctl/y","θ_ctl/u"=>"q_ctl/r","q_ctl/u"=>"to_elevator/u","to_elevator/y"=>"plant/δe"),
   sample_times= T===nothing ? (;) : (θ_ctl=Absolute(T[1]),q_ctl=Absolute(T[2])))
ic(r;s=false)=combine(set(u=(θ_ref=r,δt=sol.δt)),at("plant",set(x=(θ=sol.θ,))),at("q_ctl", s ? set(s=(u_int=-sol.δe,)) : set(x=(u_int=-sol.δe,))))
for (kq,iq,kθ,iθ) in ((0.2,0.4,2.0,0.5),(0.4,1.2,2.5,0.5),(0.4,1.2,2.0,0.5))
    println("\n### Kq=$kq,$iq Kθ=$kθ,$iθ")
    A1,B1=closed((A,b,cq),pi_ss(kq,iq)); println(" rate loop closed: ",osc(A1)," real ",re(A1))
    C1=[cθ zeros(1,1)]; A2,B2=closed((A1,B1,C1),pi_ss(kθ,iθ)); println(" both closed: ",osc(A2)," real ",re(A2))
    println(" rate loop crossover ", cross(s->(kq+iq/s)*(cq*((s*I-A)\b))[1]), "  attitude ", cross(s->(kθ+iθ/s)*(C1*((s*I-A1)\B1))[1]))
    # cut at the elevator command, both loops
    println(" cut at the command: ", cross(s->(kq+iq/s)*((cq+(kθ+iθ/s)*cθ)*((s*I-A)\b))[1]))
    l=Simulation(hold(kq,iq,kθ,iθ);h_max=1//200); init!(l,ic(sol.θ))
    lin=linearize(l, taps(x=(; get_state("plant",(:V,:γ,:θ,:q))..., a=get_state("q_ctl",:u_int), c=get_state("θ_ctl",:u_int)), u=(θ_ref=get_input("",:θ_ref),), y=(θ=get_output("plant",:θ),)))
    println(" framework vs composition: ", maximum(abs,Matrix(lin.A)-A2)," ",maximum(abs,Matrix(lin.B)-B2), "  dc gain ", (lin.D-lin.C*(lin.A\lin.B))[1])
    st(s)=(run!(s;t_end=9.0); series(s,reads(θ=get_output("plant",:θ),V=get_output("plant",:V))))
    init!(l,ic(sol.θ+0.05)); c=st(l); println(" continuous: overshoot ", round((maximum(c.θ)-sol.θ)/0.05-1;digits=3)," at ",c.t[argmax(c.θ)]," err@9s ",round((c.θ[end]-sol.θ-0.05)/0.05;digits=3)," V@9 ",round(c.V[end];digits=2))
    for T in ((1//50,1//50),(1//50,1//200))
        d=Simulation(hold(kq,iq,kθ,iθ;T);h_max=1//200); init!(d,ic(sol.θ+0.05;s=true)); f=st(d)
        println(" discrete $T: overshoot ", round((maximum(f.θ)-sol.θ)/0.05-1;digits=3), " gap ", round(maximum(abs,f.θ-c.θ);digits=5))
    end
end
println("\n### rate loop alone as the chapter's loop, Kq=.4,1.2: step of 0.05 rad/s held")
g=Group((; plant=E.Longitudinal(), q_ctl=PID(Kp=0.4,Ki=1.2), to_elevator=Fn{Float64}(-)); input_wires=("q_ref"=>"q_ctl/r","δt"=>"plant/δt"), local_wires=("plant/q"=>"q_ctl/y","q_ctl/u"=>"to_elevator/u","to_elevator/y"=>"plant/δe"))
l=Simulation(g;h_max=1//200); init!(l,combine(set(u=(q_ref=0.05,δt=sol.δt)),at("plant",set(x=(θ=sol.θ,))),at("q_ctl",set(x=(u_int=-sol.δe,))))); run!(l;t_end=20.0)
f=series(l,reads(q=get_output("plant",:q),θ=get_output("plant",:θ),V=get_output("plant",:V)))
for t in (0.5,1,2,5,10,20); println("  t=$t q=",round(f(Float64(t)).q;digits=4)," θ=",round(f(Float64(t)).θ;digits=3)," V=",round(f(Float64(t)).V;digits=1)); end
A1,_=closed((A,b,cq),pi_ss(0.4,1.2)); println("  smallest |eig|: ", minimum(abs,eigvals(A1)))
