import Redstone: Simulation, trim!, set, init!, run!, series, reads, get_output, get_state, get_input, at, combine, override, linearize, labeled, taps, Group, Absolute, Relative, Deployment
import Redstone.Library: PID, DiscretePID, Fn, FirstOrderLag
import RedstoneExamples as E
import ComponentArrays
using LinearAlgebra
sim = Simulation(E.Longitudinal(); h_max=1//100)
sol = trim!(sim, E.level_flight()).solution
println("== ch4 long step")
loop = Simulation(E.pitch_hold(); h_max=1//200)
tp(r; s=:x) = combine(set(u=(θ_ref=r, δt=sol.δt)), at("plant", set(x=(θ=sol.θ,))), at("θ_ctl", s==:x ? set(x=(u_int=-sol.δe,)) : set(s=(u_int=-sol.δe,))))
init!(loop, tp(sol.θ+0.05)); run!(loop; t_end=120.0)
f = series(loop, reads(θ=get_output("plant",:θ), V=get_output("plant",:V)))
ref = sol.θ+0.05
for t in (2,3,4,4.5,5,6,8,9,10,12,15,20,30,40,60,80,100,120)
    println(t, "  err=", f(Float64(t)).θ-ref, "  frac=", (f(Float64(t)).θ-ref)/0.05, " V=", f(Float64(t)).V)
end
late = f.t .> 3
i = argmin(f.θ[late]); println("min after 3 s: ", f.θ[late][i]-ref, " at ", f.t[late][i])
println("== linear undelayed / delayed peaks")
lt = taps(x=(; get_state("plant",(:V,:γ,:θ,:q))..., u_int=get_state("θ_ctl",:u_int)), u=(θ_ref=get_input("",:θ_ref),), y=(θ=get_output("plant",:θ),))
init!(loop, tp(sol.θ)); cl = labeled(linearize(loop, lt))
Ac=Matrix(cl.A); Bc=Matrix(cl.B); Cc=Matrix(cl.C)
st(t)=0.05*(Cc*(Ac\((exp(Ac*t)-I)*Bc)))[1]
println("linear undelayed peak ", sol.θ+maximum(st, 0:0.001:2), " linear at 9 s err ", st(9.0)-0.05)
println("== open loop short period"); ol=linearize(sim,E.longitudinal_taps()); println([(abs(s), -real(s)/abs(s)) for s in eigvals(ol.A) if imag(s)>0])
println("== ch5 climb")
mk(c=E.cruise(sol); href=1050.0) = begin
    s = Simulation(E.autopilot(sol); h_max=1//400, Δt_base=1//200)
    init!(s, override(c, set(u=(h_ref=href,)))); run!(s; t_end=120.0); s end
s = mk()
c = series(s, reads(h=get_output("plant",:h), V=get_output("plant",:V), θ=get_output("plant",:θ), γ=get_output("plant",:γ), α=get_output("plant",:α),
   hu=get_output("cascade/h_ctl",:u), hs=get_output("cascade/h_ctl",:saturated), θs=get_output("cascade/θ_ctl",:saturated), qs=get_output("cascade/q_ctl",:saturated), Vs=get_output("cascade/V_ctl",:saturated), δt=get_output("cascade",:δt), δe=get_output("cascade",:δe)))
sat(x)= (n=count(!=(0),Int.(x)); idx=findall(!=(0),Int.(x)); (seconds=n/400, first=isempty(idx) ? nothing : c.t[first(idx)], last=isempty(idx) ? nothing : c.t[last(idx)]))
for k in (:hs,:θs,:qs,:Vs); println(k," ",sat(getproperty(c,k))); end
for t in 0:0.5:22; r=c(Float64(t)); println(t, "  h=",round(r.h;digits=2)," V=",round(r.V;digits=2)," θ=",round(r.θ;digits=3)," θref=",round(r.hu;digits=3)," γ=",round(r.γ;digits=3)," δt=",round(r.δt;digits=3)," sat h/θ/q/V=",Int(r.hs),Int(r.θs),Int(r.qs),Int(r.Vs)); end
println("== cruise without yf")
c2 = combine(set(u=(h_ref=1000.0,V_ref=50.0)), at("plant",set(x=(θ=sol.θ,))), at("cascade/h_ctl",set(s=(u_int=sol.θ,))), at("cascade/q_ctl",set(s=(u_int=-sol.δe,))), at("cascade/V_ctl",set(s=(u_int=sol.δt,))))
s2=mk(c2); println("identical h without yf: ", series(s2, reads(h=get_output("plant",:h))).h == c.h)
println("== pitch step through the cascade's inner loops, continuous and discrete attitude ref")
inner = Group((; plant=E.Longitudinal(), θ_ctl=PID(Kp=2.0,Ki=0.5), q_ctl=PID(Kp=0.2,Ki=0.4), neg=Fn{Float64}(-), lag=FirstOrderLag(τ=0.05,x0=sol.δe));
   input_wires=("θ_ref"=>"θ_ctl/r","δt"=>"plant/δt"), local_wires=("plant/θ"=>"θ_ctl/y","plant/q"=>"q_ctl/y","θ_ctl/u"=>"q_ctl/r","q_ctl/u"=>"neg/u","neg/y"=>"lag/u","lag/y"=>"plant/δe"))
is = Simulation(inner; h_max=1//200)
ic(r)=combine(set(u=(θ_ref=r,δt=sol.δt)), at("plant",set(x=(θ=sol.θ,))), at("q_ctl",set(x=(u_int=-sol.δe,))))
init!(is, ic(sol.θ))
il = linearize(is, taps(x=(; get_state("plant",(:V,:γ,:θ,:q))..., a=get_state("θ_ctl",:u_int), b=get_state("q_ctl",:u_int), l=get_state("lag",:x)), u=(θ_ref=get_input("",:θ_ref),), y=(θ=get_output("plant",:θ),)))
println("cascade pitch eig: ", eigvals(il.A)); println([(ω=abs(s),ζ=-real(s)/abs(s)) for s in eigvals(il.A) if imag(s)>0])
init!(is, ic(sol.θ+0.05)); run!(is; t_end=9.0); g=series(is, reads(θ=get_output("plant",:θ))); println("cascade pitch step overshoot ", (maximum(g.θ)-sol.θ)/0.05-1)
# loop crossovers
A=il.A; 
