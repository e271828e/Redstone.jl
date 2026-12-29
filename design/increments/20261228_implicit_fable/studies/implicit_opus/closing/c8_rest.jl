# the docs' own example: a relative speed at rest, two bodies, one with a stiff actuator
include("c2_defs.jl")
f=(t,x)->(w=x[2]-x[3]; F=0.3*norm(SVector(w,0*w)); SVector(1e5*(cos(t)-x[1])-F, -x[2], -x[3]))
go("two bodies at rest",f,SVector(1.0,0,0),R(1e-3),D(1e-3))
