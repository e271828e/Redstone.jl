const G = Ref((0.2,0.4,2.0,0.5))
include(joinpath(@__DIR__,"ex_param/src/RedstoneExamples.jl"))
const E = RedstoneExamples
import Redstone: Simulation, trim!, init!, run!, step!, stage!, series, reads, get_output, override, set
const sol = trim!(Simulation(E.Longitudinal();h_max=1//100),E.level_flight()).solution
quiet=(q=0.0,θ=0.0,γ=0.0,h=0.0,V=0.0)
function climb(t0, psd)
    s=Simulation(E.autopilot(sol;noise_psd=psd);h_max=1//400,Δt_base=1//200)
    init!(s, t0==0 ? override(E.cruise(sol),set(u=(h_ref=1050.0,))) : E.cruise(sol))
    if t0>0; step!(s;t_until=t0); stage!(s,"h_ref"=>1050.0); end
    run!(s;t_end=t0+60)
    c=series(s,reads(h=get_output("plant",:h),V=get_output("plant",:V),sθ=get_output("cascade/θ_ctl",:saturated),sh=get_output("cascade/h_ctl",:saturated),sV=get_output("cascade/V_ctl",:saturated)))
    m=accumulate(max,c.h)
    r(x)=round(x;digits=2)
    (V=r(maximum(abs,c.V.-50)), peak=r(maximum(c.h)), sink=r(maximum(m.-c.h)), within1=r(c.t[findlast(h->abs(h-1050)>1,c.h)]-t0),
     satθ=r(count(x->Int(x)!=0,c.sθ)/400), sath=r(count(x->Int(x)!=0,c.sh)/400), satV=r(count(x->Int(x)!=0,c.sV)/400))
end
for g in ((0.2,0.4,2.0,0.5),(0.3,0.8,2.0,0.5),(0.4,1.2,1.8,0.4),(0.4,1.2,2.0,0.5),(0.4,1.2,2.5,0.5))
    G[]=g; println(g)
    for (n,p) in (("noise",E.sensor_noise_psd),("quiet",quiet)), t0 in (0,5); println("   step at $t0 s, $n: ",climb(t0,p)); end
end
