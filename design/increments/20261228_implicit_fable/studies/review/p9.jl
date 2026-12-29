include("pre.jl")
println("nansafe ",ForwardDiff.NANSAFE_MODE_ENABLED)
struct DragLag<:AbstractComponent end
Redstone.x_init(::DragLag)=(r=0.0,v=SVector(0.0,0.0),lag=1.0); Redstone.y_types(::DragLag)=Float64; Redstone.y_state(::DragLag,(;x))=x.r
Redstone.x_deriv(::DragLag,(;x,t))=(r=x.v[1],v= -norm(x.v)*x.v,lag=-1e4*(x.lag-cos(t)-norm(x.v)))
cases=["parked body, lag on norm(v)"=>single(DragLag()),"clock sqrt"=>single(Fl((t,x)->-1e4*(x-cos(t)-sqrt(max(t-2,0.0))),1.0)),
"tank sqrt(x) at 0"=>single(Fl((t,x)->-sqrt(max(x,0.0)),0.0)),"incidence atan(0,0)"=>single(Fl((t,x)->SVector(0.0,0.0,-1e4*(x[3]-cos(t)-atan(x[2],x[1]))),SVector(0.0,0.0,1.0)))]
for (n,r) in cases, a in (BS3(),Rodas5P(),BS3(reltol=1e-6,abstol=1e-9),Rodas5P(reltol=1e-6,abstol=1e-9))
 q=go(r,a,1.0;h_max=1); println(rpad(n,30),rpad(string(a),44)," att ",q.att," x ",round.(q.x,digits=7)," ",kinds(q.diag))
end
