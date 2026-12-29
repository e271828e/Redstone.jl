include("pre.jl")
A=(BS3(),DP5(),Rodas5P(),BS3(reltol=1e-6,abstol=1e-9),DP5(reltol=1e-6,abstol=1e-9),Rodas5P(reltol=1e-6,abstol=1e-9))
cases = [
 "le jump at tick" => (Group((;c=Fl((t,x)->-x + (t<=1 ? 0.0 : 1.0),1.0),b=TickCounter()); sample_times=(;b=Absolute(1//1))), 2.0, (;h_max=1//2), x->nothing),
 "lt jump at tick" => (Group((;c=Fl((t,x)->-x + (t<1 ? 0.0 : 1.0),1.0),b=TickCounter()); sample_times=(;b=Absolute(1//1))), 2.0, (;h_max=1//2), nothing),
 "jump mid-step" => (single(Fl((t,x)->-x + (t<0.777 ? 0.0 : 1.0),1.0)), 2.0, (;h_max=1//2), nothing),
 "jump mid stiff" => (single(Fl((t,x)->-1e4*(x - (t<0.777 ? 0.0 : 1.0)),1.0)), 2.0, (;h_max=1//2), nothing),
 "jump at start le0" => (single(Fl((t,x)->-x + (t<=0 ? 0.0 : 1.0),1.0)), 1.0, (;h_max=1//2), nothing),
 "sqrt t forcing" => (single(Fl((t,x)->-x + sqrt(t),1.0)), 1.0, (;h_max=1//2), nothing),
 "abs x flow" => (single(Fl((t,x)->-sign(x)*1.0+sin(t)*0.1,0.5)), 1.0, (;h_max=1//2), nothing),
 "unstable" => (single(Fl((t,x)->50x,1.0)), 1.0, (;h_max=1//2), nothing),
 "nan time deriv" => (single(Fl((t,x)->-x + (t>0.5 && t<0.5+1e-9 ? NaN : 0.0),1.0)), 1.0, (;h_max=1//2), nothing),
]
for (name,(rig,te,kw,_)) in cases, a in A
    r = try go(rig,a,te;kw...) catch e; (; err=sprint(showerror,e)[1:min(end,200)]) end
    haskey(r,:err) ? println(rpad(name,20),a," ERR ",r.err) : println(rpad(name,20),rpad(string(a),45)," steps ",r.steps," att ",r.att," rej ",r.rej," x ",r.x," ",kinds(r.diag))
end
