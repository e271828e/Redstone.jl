# P1: does one sqrt at zero drop only its own coupling, or the whole row? Steps with and without it.
using Redstone, ForwardDiff, StaticArrays, LinearAlgebra
import Redstone: Model, Simulation, init!, step!, run!, set, state, Rodas5P, BS3, DP5, AbstractComponent, x_init, x_deriv, y_state, y_types, series, reads, Group, Library
struct Lateral{F} <: AbstractComponent; f::F; x0::SVector{3,Float64}; end
Redstone.x_init(c::Lateral)=c.x0; Redstone.y_types(::Lateral)=(a=Float64,); Redstone.y_state(::Lateral,(;x))=(a=x[1],); Redstone.x_deriv(c::Lateral,(;x,t))=c.f(t,x)
λ=1e5
flows = ("no sqrt" => (t,x)->SVector(-λ*(x[1]-cos(t)), -x[2], -x[3]),
  "sqrt(vy²+vz²) at 0" => (t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*sqrt(x[2]^2+x[3]^2), -x[2], -x[3]),
  "norm" => (t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*norm(SVector(x[2],x[3])), -x[2], -x[3]),
  "sqrt, but 1e-9 off zero" => (t,x)->SVector(-λ*(x[1]-cos(t)) - 0.1*sqrt(x[2]^2+x[3]^2), -x[2], -x[3]))
for (n,f) in flows, A in (Rodas5P(), DP5())
    x0 = SVector(1.0, startswith(n,"sqrt, but") ? 1e-9 : 0.0, 0.0)
    s=Simulation(Lateral(f,x0); h_max=1, algorithm=A); init!(s); run!(s; t_end=1.0); el=@elapsed (init!(s); run!(s; t_end=1.0))
    J = A isa Rodas5P ? s.model.stepper.jacobian.by_state[1,:] : nothing
    println(rpad(n,26), rpad(nameof(typeof(A)),9), "steps ", length(series(s,reads()).t)-1, "  x1 ", state(s,"")[1], "  row 1 ", J, "  ", round(1e3el;digits=2), " ms")
end
