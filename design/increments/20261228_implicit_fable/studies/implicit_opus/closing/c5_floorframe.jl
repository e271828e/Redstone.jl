include("c2_defs.jl")
e(t,x)=sqrt(x[2])+sqrt(-x[2])
for (n,w) in (("beside a wall",e),("beside no wall",(t,x)->0.0*x[2]))
    s=Simulation(V((t,x)->SVector(-(x[1]-cos(t))+w(t,x), 0.0*x[2]+(t>=0.1 ? oftype(x[2],Inf) : zero(x[2]))),SVector(1.0,0.0));h_max=1//5,h_min=1//10,algorithm=R(1e-1)); init!(s)
    try run!(s;t_end=1.0); catch err; println(n,": ",err.cursor,"\n   ",first(sprint(showerror,err),110)); end
end
