# How far the first attempt's stages reach, whether it throws, and a Dual run's steps.
include(joinpath(ARGS[1], "test/repl.jl"))
import Redstone: DP5, BS3, ServiceDual
const REACH = Ref(0.0)
struct Tank <: AbstractComponent end               # draining through a sqrt: throws below zero
Redstone.x_init(::Tank) = 1.0; Redstone.y_types(::Tank) = Float64; Redstone.y_state(::Tank, (; x)) = x
Redstone.x_deriv(::Tank, (; x)) = -0.1 * sqrt(x)
struct Osc <: AbstractComponent end
Redstone.x_init(::Osc) = (q = 1.0, v = 0.0); Redstone.y_types(::Osc) = (q = Float64,); Redstone.y_state(::Osc, (; x)) = (q = x.q,)
Redstone.x_deriv(::Osc, (; x)) = (REACH[] = max(REACH[], abs(ForwardDiff.value(x.q))); (q = x.v, v = -x.q))
for hm in (1, 3, 10, 30, 100, 1000), A in (BS3, DP5)
    REACH[] = 0; s = Simulation(Osc(); h_max = hm, algorithm = A(reltol = 1e-6)); init!(s, set()); step!(s)
    tank = try; t = Simulation(Tank(); h_max = hm, algorithm = A(reltol = 1e-6)); init!(t, set()); step!(t); "runs"; catch e; "throws $(nameof(typeof(e)))"; end
    println("h_max $hm $A  largest |q| in the first step's stages ", round(REACH[]; sigdigits = 2), "  first step ", round(Float64(s.model.exec.clock.t); sigdigits = 2), "  tank ", tank)
end
seq(T) = (m = Model(Osc(), T; h_max = 5, algorithm = DP5(reltol = 1e-6)); init!(m, set()); [(step!(m); ForwardDiff.value(m.exec.clock.t)) for _ in 1:60])
println("Dual run takes the Float64 run's steps: ", seq(Float64) == seq(ServiceDual))
