# A run restored from a checkpoint under DP5, and the h_max from which a tank's first step throws.
include(joinpath(ARGS[1], "test/repl.jl"))
import Redstone: DP5, BS3
struct Osc <: AbstractComponent end
Redstone.x_init(::Osc) = (q = 1.0, v = 0.0); Redstone.y_types(::Osc) = (q = Float64,); Redstone.y_state(::Osc, (; x)) = (q = x.q,)
Redstone.x_deriv(::Osc, (; x)) = (q = x.v, v = -x.q)
struct Tank <: AbstractComponent end
Redstone.x_init(::Tank) = 1.0; Redstone.y_types(::Tank) = Float64; Redstone.y_state(::Tank, (; x)) = x
Redstone.x_deriv(::Tank, (; x)) = -0.1 * sqrt(x)
mk() = Simulation(Osc(); h_max = 5, algorithm = DP5(reltol = 1e-6))
a = mk(); init!(a, set()); step!(a; steps = 15); c = checkpoint(a); step!(a; steps = 60)
b = mk(); restore!(b, c); step!(b; steps = 60)
println("restored DP5 run bit-identical: ", state(a, "") == state(b, "") && a.model.exec.clock.t == b.model.exec.clock.t)
for A in (BS3, DP5)
    ok(h) = try; t = Simulation(Tank(); h_max = h, algorithm = A(reltol = 1e-6)); init!(t, set()); step!(t); true; catch; false; end
    println(A, " tank: h_max that throw in the first step: ", [h for h in 10:30 if !ok(h)])
end
