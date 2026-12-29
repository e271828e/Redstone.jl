include("pre.jl")
struct Lag2{F,U}<:AbstractComponent; f::F; proto::U; end
Redstone.x_init(::Lag2)=1.0; Redstone.u_types(c::Lag2)=typeof(c.proto); Redstone.y_types(::Lag2)=Float64; Redstone.y_state(::Lag2,(;x))=x
Redstone.x_deriv(c::Lag2,(;x,u,t))= -1e4*(x-cos(t)-c.f(u,t))
rooted(f,v)=Group((;c=Lag2(f,v)); input_wires=("u"=>"c/u",))
z3=SVector(0.0,0.0,0.0)
for (n,r,u) in ["clock sqrt(max(t-2,0))"=>(rooted((u,t)->sqrt(max(t-2,0.0)),0.0),0.0), "clock if t>2"=>(rooted((u,t)->t>2 ? sqrt(t-2) : zero(t),0.0),0.0),
   "root norm(u), u=0"=>(rooted((u,t)->norm(u),z3),z3), "root norm(u), u=1e-9"=>(rooted((u,t)->norm(u),z3),z3 .+1e-9), "root sqrt(u)"=>(rooted((u,t)->sqrt(u),0.0),0.0)] .|> (p->(p[1],p[2]...)), a in (BS3(),Rodas5P(),Rodas5P(reltol=1e-6,abstol=1e-9))
  m=Model(r;algorithm=C(a),h_max=1); init!(m,set(u=(u=u,))); st=0
  while m.executor.clock.t<1.0; step!(m;land_at=1.0); st+=1; end
  println(rpad(n,26),rpad(string(a),44)," att ",m.stepper.n," rej ",m.stepper.rej," err ",m.executor.xbuf[1]-(1e8cos(1.0)+1e4sin(1.0))/(1e8+1)," ",kinds(m.step_diag.batch))
  isempty(m.step_diag.batch.ring) || a!=Rodas5P() || println("   ",Redstone.logline(m.step_diag.batch.ring[1]))
end
