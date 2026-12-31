using Redstone, ForwardDiff, StaticArrays, LinearAlgebra
import Redstone: Model, init!, step!, Rodas5P, AbstractComponent, NonfinitePartial, message, linearize
struct V{F,N} <: AbstractComponent; f::F; x0::SVector{N,Float64}; end
Redstone.x_init(c::V) = c.x0
Redstone.y_types(::V) = Float64
Redstone.y_state(::V, (; x)) = x[1]
Redstone.x_deriv(c::V, (; x, t)) = c.f(x, t)
println("nansafe ", ForwardDiff.NANSAFE_MODE_ENABLED)
for (name, f, x0) in (("parked, norm", (x,t)->SVector(-x[1], -x[2], (norm(SVector(x[1],x[2])) - x[3])/1e-2), SVector(0.0,0,0)),
                      ("empty tank, sqrt(h)", (x,t)->(q=sqrt(x[1]); SVector(-q, (q-x[2])/1e-2)), SVector(0.0,0)))
    m = Model(V(f, x0); h_max = 1//10, algorithm = Rodas5P()); init!(m)
    J = Redstone.flow_jacobian!(m.stepper.jacobian, m.executor)
    println(name, "\n  raw partials by the state ", J.by_state)
    step!(m); println("  episodes open ", count(!=(Redstone.NO_STEP), m.partial_steps))
end
