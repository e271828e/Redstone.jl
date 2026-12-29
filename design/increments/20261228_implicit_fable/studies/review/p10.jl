include("pre.jl")
rig=Group((;(Symbol(:c,i)=>Fl((t,x)->SVector(x[2],-x[1]*x[3]+sin(x[2]),-norm(x)*x[3]+exp(-x[1]^2)),SVector(0.1i,0.2,0.3)) for i in 1:6)...))
m=Model(rig;h_max=1,algorithm=Rodas5P()); init!(m); J=m.stepper.jacobian; e=m.executor
f(J,e)=(for _ in 1:1000; state_jacobian!(J,e); end); f(J,e)
println("nansafe ",ForwardDiff.NANSAFE_MODE_ENABLED," jacobian us ",minimum(@elapsed(f(J,e)) for _ in 1:300)*1e3, " alloc ",allocated_bytes(state_jacobian!,J,e))
