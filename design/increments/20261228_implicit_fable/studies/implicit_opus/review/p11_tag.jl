using Redstone, ForwardDiff, StaticArrays
import Redstone: Model, Group, init!, attempt!, set, Rodas5P, ServiceDual, _seed, AbstractComponent, x_init, x_deriv, y_state, y_types, u_types
struct K <: AbstractComponent end
Redstone.x_init(::K)=SVector(1.0,2.0); Redstone.u_types(::K)=(d=Float64,); Redstone.y_types(::K)=(a=Float64,); Redstone.y_state(::K,(;x))=(a=x[1],); Redstone.x_deriv(::K,(;x,u))=SVector(-u.d*x[1]*x[2],u.d-x[2]^2)
r=Group((k=K(),);input_wires=("d"=>"k/d",))
g(T,d)=(m=Model(r,T;h_max=1,algorithm=Rodas5P());init!(m,set(u=(d=d,)));ok=attempt!(m.stepper,m,T(0.2));(m.stepper.jacobian.by_state,copy(Redstone.end_point(m.stepper))))
(J,x)=g(ServiceDual,_seed(0.7,1,1:8)); (J0,x0)=g(Float64,0.7); println("jacobian values equal ",ForwardDiff.value.(J)==J0,"  ends equal ",ForwardDiff.value.(x)==x0); a,b=g(Float64,0.7+1e-6)[2],g(Float64,0.7-1e-6)[2]
println("partials ",ForwardDiff.partials.(x,1)," central difference ",(a-b)/2e-6)
