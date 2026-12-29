# Conference debug: what the displaced pass does in N11 and N07 on the branch that has it.
using Redstone, StaticArrays, LinearAlgebra, Logging, Printf
const R = Redstone
import Redstone: AbstractComponent, Model, Rodas5P, x_init, y_types, y_state, x_deriv, Group, init!, step!
quiet(f) = with_logger(f, NullLogger())
struct Natural{F,X} <: AbstractComponent; f::F; x₀::X; end
x_init(c::Natural) = c.x₀; y_types(::Natural) = Float64; y_state(::Natural, (; x)) = first(x); x_deriv(c::Natural, (; x)) = c.f(x)
const e1 = SVector(1.0, 0.0, 0.0)
println("N11, 1 - sqrt(level) from an empty tank:")
m = quiet(() -> Model(Group((; c = Natural(x -> 1 - sqrt(x), 0.0))); h_max = 10, h_min = 1//10^9, algorithm = Rodas5P()))
try
    quiet(() -> (init!(m); while R._seconds(m.executor.clock.t) < 1; step!(m; land_at = 1.0); end))
catch err
    println(first(sprint(showerror, err), 700))
end
if hasproperty(m.stepper, :jacobian) && hasproperty(m.stepper.jacobian, :by_state)
    println("  the Jacobian at the throw: ", m.stepper.jacobian.by_state, "  lost ", m.stepper.jacobian.lost)
end
println("N07, x' = e1 - (0, 0, 0.1 atan(x3, x1)) from rest: the state and the Jacobian after each of the first steps")
m = quiet(() -> Model(Group((; c = Natural(x -> e1 - SVector(0.0, 0.0, 0.1 * atan(x[3], x[1])), zeros(SVector{3,Float64})))); h_max = 10, h_min = 1//10^9, algorithm = Rodas5P()))
quiet(() -> init!(m))
for k in 1:4
    quiet(() -> step!(m; land_at = 1.0))
    J = hasproperty(m.stepper, :jacobian) ? (hasproperty(m.stepper.jacobian, :by_state) ? m.stepper.jacobian.by_state : m.stepper.jacobian.matrix) : nothing
    @printf("  t = %.3g  x = %s\n", R._seconds(m.executor.clock.t), string(m.executor.xbuf))
    k == 1 && println("  the Jacobian of the last attempt, row 3: ", J[3, :])
end
