# The frame of a framework throw after a caught one; a switch crossed by the displaced state.
include("c2_defs.jl")
import Redstone: StepError
e(t,x)=sqrt(x[2])+sqrt(-x[2])
for (n,w) in (("beside a wall",e),("beside no wall",(t,x)->0.0*x[2]))
    s=Simulation(V((t,x)->SVector(-(x[1]-cos(t))+w(t,x), 0.0*x[2]+(t>0.5 ? oftype(x[2],Inf) : zero(x[2]))),SVector(1.0,0.0));h_max=1//10,algorithm=R(1e-3)); init!(s)
    try run!(s;t_end=1.0); catch err; println(n,": ",err.cursor,"\n   ",first(sprint(showerror,err),300)); end
end
println("-- displaced into a contact, at rest on its edge")
for k in (0.0,1e4,1e8)
  # x2 height, x3 speed held at the edge x2=0; the first rate has a speed norm
  f=(t,x)->SVector(-1e5*(x[1]-cos(t))-0.1sqrt(x[3]^2)-(x[2]>0 ? k*x[2] : zero(x[2])), x[3], (x[2]>0 ? -k*x[2] : zero(x[2]))-x[3])
  go("switch k=$k",f,SVector(1.0,0,0),R(1e-3),R(1e-6))
end
