# Lost rows at a Dual against the Float64 twin; allocations; cursor and frames after a caught throw; extremes; cost of a throw.
include("c2_defs.jl")
import Redstone: ServiceDual, evaluate!, step!, checkpoint_stepper, StepError, checkpoint, restore!, attempt!, discontinuity!, _seconds, _evaluate_jacobian!
val(x)=ForwardDiff.value(x)
seedv(x,k)=ServiceDual(x,ForwardDiff.Partials(ntuple(j->j==k ? 1.0 : 0.0,8)))
const λ=1e4
alloc(m)=(step!(m); a=0; for _ in 1:5; a+=@allocated(step!(m)); end; a)
allocj(m)=(j=m.stepper.jacobian;c=m.stepper.control;_evaluate_jacobian!(j,m,c,1e-3);@allocated(_evaluate_jacobian!(j,m,c,1e-3)))
stiff(e)=(t,x)->SVector(-λ*(x[1]-cos(t))+e(t,x), -x[2]+0.0x[1])
wall=(t,x)->sqrt(x[2])+sqrt(-x[2])
ex=("sqrt"=>(t,x)->0.1sqrt(x[2]^2),"hypot"=>(t,x)->0.1sqrt((x[2]-x[2]*cos(t))^2),"edge-"=>(t,x)->sqrt(1-(1+x[2]*exp(t))),"wall"=>wall,"kink sqrt|x|"=>(t,x)->sqrt(abs(x[2])))
for (n,e) in ex
    a=Model(V(stiff(e),SVector(1.0,0.0));h_max=1,algorithm=R(1e-4)); init!(a)
    b=Model(V(stiff(e),SVector(1.0,0.0)),ServiceDual;h_max=1,algorithm=R(1e-4)); init!(b)
    copyto!(b.executor.xbuf,[seedv(1.0,1),seedv(0.0,2)]); b.fresh=false
    same=true; k=0
    for i in 1:25
        step!(a); step!(b); k=i
        same&= val(b.executor.clock.t)==a.executor.clock.t && val.(b.executor.xbuf)==a.executor.xbuf && checkpoint_stepper(a.stepper)==checkpoint_stepper(b.stepper) && a.stepper.jacobian.lost==b.stepper.jacobian.lost && val.(b.stepper.jacobian.by_state)==a.stepper.jacobian.by_state
        same || break
    end
    println(rpad(n,14),"same ",same," over ",k,"  t ",a.executor.clock.t," lost ",a.stepper.jacobian.lost,"  finite partials ",all(v->all(isfinite,ForwardDiff.partials(v)),b.executor.xbuf), "  allocs F ",(alloc(a),allocj(a)),"  D ",(alloc(b),allocj(b)), "  cursor ",(a.executor.cursor.phase,a.executor.cursor.index,a.executor.cursor.attempt,a.executor.cursor.comp))
end
for A in (R(1e-4),DP5())
 m=Model(V((t,x)->SVector(-x[1]+norm(SVector(x[2],2x[2])),-x[2]),SVector(1.0,0.0)),ServiceDual;h_max=1,algorithm=A)
 println("norm at a Dual, ",nameof(typeof(A)),": ",try init!(m); step!(m); m.executor.xbuf[1] catch e first(sprint(showerror,e),250) end)
end
println("-- many states: throw in a pass, eight passes")
f9=(t,x)->SVector(ntuple(i->i==1 ? -λ*(x[1]-cos(t))+wall(t,SVector(0.0*x[1],x[9])) : -x[i],Val(9)))
m=Model(V(f9,SVector(1.0,zeros(8)...));h_max=1,algorithm=R(1e-3)); init!(m); step!(m); println(m.stepper.jacobian.lost, " ", m.executor.cursor, " row1 ", m.stepper.jacobian.by_state[1,:])
println("-- frames")
mk(flow)=(s=Simulation(V(flow,SVector(1.0,0.0));h_max=1,algorithm=R(1e-3));init!(s);s)
s=mk(stiff((t,x)->(_seconds(x[2])>0 && t>0.1 && throw(InterruptException()); sqrt(x[2]))))
cp=checkpoint(s)
try run!(s;t_end=2.0) catch e; println(typeof(e)); println(first(sprint(showerror,e),400)); end
# a stage throw right after a caught one
n=Ref(0)
s=mk((t,x)->(x isa SVector{2,Float64} && t>0.2 && (n[]+=1)==3 && error("stage"); stiff(wall)(t,x)))
try run!(s;t_end=2.0) catch e; println(first(sprint(showerror,e),400)); println(e.cursor) end
println("-- time alone lost, off zero and at a large clock")
for t0 in (0.0,1e6,1e9)
    f=(t,x)->SVector(-1e4*(x[1]-1)+sqrt(abs(t-t0)),-x[2])
    s=Simulation(V(f,SVector(1.0,1.0));h_max=1,algorithm=R(1e-3)); try init!(s;t0); run!(s;t_end=t0+2.0); println(t0," steps ",latest(s).boundary," x ",state(s,"")) catch e println(t0," ",first(sprint(showerror,e),150)) end
end
println("-- magnitudes")
for sc in (1e-30,1e-9,1.0,1e9,1e150), at in (1e-6,1e-12,1e-160), r in (1e-3,1e-13)
    f=(t,x)->SVector(-1e4*(x[1]-sc*cos(t))+0.1sqrt(abs(x[2]-sc)),0*x[2])
    s=Simulation(V(f,SVector(sc,sc));h_max=1,algorithm=Rodas5P(reltol=r,abstol=at)); try init!(s); step!(s); j=s.model.stepper.jacobian; println("x~$sc abstol $at reltol $r lost ",j.lost," J ",j.by_state[1,:]) catch e println("x~$sc $at $r ",first(sprint(showerror,e),150)) end
end
println("-- cost of a caught pair of throws")
m=Model(V(stiff(wall),SVector(1.0,0.0));h_max=1,algorithm=R(1e-3)); init!(m); g=m.stepper
_evaluate_jacobian!(g.jacobian,m,g.control,1e-3); println("both throw ",minimum(@elapsed(_evaluate_jacobian!(g.jacobian,m,g.control,1e-3)) for _ in 1:200)*1e6," µs ", @allocated(_evaluate_jacobian!(g.jacobian,m,g.control,1e-3))," B")
