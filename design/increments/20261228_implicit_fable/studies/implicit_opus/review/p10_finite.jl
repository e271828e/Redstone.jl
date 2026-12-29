using Redstone, StaticArrays
import Redstone: Model, init!, attempt!, Rodas5P, AbstractComponent, x_init, x_deriv, y_state, y_types
struct Two{F} <: AbstractComponent; f::F; end
Redstone.x_init(::Two)=SVector(1.0,1.0); Redstone.y_types(::Two)=(a=Float64,); Redstone.y_state(::Two,(;x))=(a=x[1],); Redstone.x_deriv(c::Two,(;x,t))=c.f(t,x)
for bad in (1,2)
    met=Ref(0); f=(t,x)->(eltype(x)===Float64 && !all(isfinite,x) && (met[]+=1); r=t>0.1 ? oftype(x[1],Inf) : -x[1]; bad==1 ? SVector(r,-x[2]) : SVector(-x[1],r))
    m=Model(Two(f);h_max=1,algorithm=Rodas5P());init!(m);met[]=0; ok=attempt!(m.stepper,m,0.25); println("lost state $bad: accepted $ok, model met a nonfinite state $(met[]) times")
end
