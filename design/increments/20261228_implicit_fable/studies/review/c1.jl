include("pre.jl")
import Redstone.Library: Junction, Fn
w(r)=[(x.path,x.port,x.stage) for x in warnings(Deployment(r;h_max=1,algorithm=Rodas5P()))]
println("Fn pinned out: ", try w(Group((;l=Fl((t,x)->-x,1.0), f=Fn{Float64,Pinned{Float64}}(ForwardDiff.value)); local_wires=("l/y"=>"f/u",))) catch e; first(sprint(showerror,e),400) end)
struct Ab<:AbstractComponent; end; Redstone.x_init(::Ab)=nothing; Redstone.u_types(::Ab)=(a=NoFeedthrough{Float64},b=Pinned{Float64}); Redstone.y_types(::Ab)=Pinned{Float64}; Redstone.y_feedthrough(::Ab,(;u))=u.b
struct It<:AbstractComponent; end; Redstone.x_init(::It)=nothing; Redstone.u_types(::It)=(a=Int,f=Float32); Redstone.y_types(::It)=Pinned{Float64}; Redstone.y_feedthrough(::It,(;u))=Float64(u.a)
struct Vc<:AbstractComponent; end; Redstone.x_init(::Vc)=nothing; Redstone.u_types(::Vc)=(a=@NamedTuple{n::Int,v::SVector{2,Float64}},); Redstone.y_types(::Vc)=Pinned{Float64}; Redstone.y_feedthrough(::Vc,(;u))=ForwardDiff.value(u.a.v[1])
for (n,c,iw) in (("withheld",Ab(),("p"=>"c/a","q"=>"c/b")),("int f32",It(),("p"=>"c/a","q"=>"c/f")),("struct",Vc(),("p"=>"c/a",)))
 println(n," ",try w(Group((;c=c);input_wires=iw)) catch e; first(sprint(showerror,e),300) end)
end
