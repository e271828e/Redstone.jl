include("pre.jl")
struct Cp<:AbstractComponent end
Redstone.x_init(::Cp)=SVector(0.0,0,0,0); Redstone.u_types(::Cp)=Float64; Redstone.y_types(::Cp)=Float64; Redstone.y_state(::Cp,(;x))=x[1]
function Redstone.x_deriv(::Cp,(;x,u)); v=SVector(x[1],x[2],x[3]); a=-norm(v)*v; SVector(a...,(norm(v)+u-x[4])/1e-4); end
struct Cm<:AbstractComponent end
Redstone.s_init(::Cm)=(n=0,); Redstone.y_types(::Cm)=Float64; Redstone.y_state(::Cm,(;s))=isodd(s.n) ? -0.05 : 0.05; Redstone.s_update(::Cm,(;s))=(n=s.n+1,)
println("nansafe ",ForwardDiff.NANSAFE_MODE_ENABLED)
for a in (Rodas5P(),BS3(),Rodas5P(reltol=1e-6,abstol=1e-9),BS3(reltol=1e-6,abstol=1e-9)), al in (1,)
 q=go(Group((;c=Cp(),m=Cm());local_wires=("m/y"=>"c/u",)),a,1.0;h_max=1//100,Δt_base=1//100); println(a," att ",q.att)
end
