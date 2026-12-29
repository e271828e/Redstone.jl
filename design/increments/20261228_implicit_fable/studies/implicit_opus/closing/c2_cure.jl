# Which displacement costs the steps, and whether unequal state displacements cure equal states.
include("c2_defs.jl")
const TD=Ref(1e-3); const SD=Ref(1e-3); const SPREAD=Ref(false)
@eval Redstone function _differentiate!(jacobian::FlowJacobian{T,<:Executor{D}}, model::Model{T}, control::StepController,
                         h::Float64, ordinal::Int, side::Float64) where {T,D}
    (; executor, by_state, by_time, lost) = jacobian
    (; xbuf, clock) = model.executor
    n_x = length(xbuf)
    for before in 0:SERVICE_WIDTH:n_x
        for i in eachindex(xbuf)
            scale = control.abstol + control.reltol * abs(_seconds(xbuf[i]))
            w = $SPREAD[] ? (1 + i/n_x)/2 : 1.0
            executor.xbuf[i] = _seed_slot(D, xbuf[i] + side * $SD[] * w * scale, i - before)
        end
        executor.clock.t = _seed_slot(D, clock.t + abs(side) * $TD[] * h, n_x + 1 - before)
        evaluate!(executor)
        for slot in 1:min(SERVICE_WIDTH, n_x + 1 - before)
            column = before + slot
            for i in eachindex(xbuf)
                lost[i] >= ordinal - 1 || continue
                partial = ForwardDiff.partials(executor.ẋbuf[i], slot)
                isfinite(partial) || (lost[i] = ordinal)
                partial = _finite_part(partial)
                column > n_x ? (by_time[i] = partial) : (by_state[i, column] = partial)
            end
        end
    end
    nothing
end
λ=1e5
two=(t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*sqrt((x[2]-x[3])^2), -x[2], -x[3])
q(Δ)=sign(Δ)*sqrt(abs(Δ))
hyd=(t,x)->(f=q(x[1]-x[2]); SVector(1e4*(1+sin(t)-x[1])-f, 1e4*(1+sin(t)-x[2])+f))
for (td,sd,sp) in ((1e-3,1e-3,false),(1e-3,1e-3,true),(1e-3,1e-6,true),(1e-6,1e-3,true),(1e-8,1e-3,true),(0.0,1e-3,true))
  TD[]=td; SD[]=sd; SPREAD[]=sp
  println("=== time $td state $sd spread $sp")
  go("equal pair",two,SVector(1.0,1,1),R(1e-3))
  go("orifice",hyd,SVector(1.0,1),R(1e-3))
  for r in (1e-6,1e-8,1e-10), λ2 in (1.0,1e4)
    f1=(t,x)->SVector(-λ2*(x[1]-cos(3t))+x[1]*sin(t)+0.1sqrt(x[2]^2), -x[2])
    go("λ=$λ2 sqrt",f1,SVector(1.0,0),R(r))
  end
  go("sqrt(t) + pole",(t,x)->SVector(-1e4*(x[1]-cos(t))+sqrt(t),),SVector(1.0),R(1e-6))
end
