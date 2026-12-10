using Redstone, Printf
import Redstone: AbstractComponent, x_init, y_types, y_state, x_deriv, Simulation, BS3, init!, run!, state
struct Rob <: AbstractComponent end
x_init(::Rob) = (a = 1.0, b = 0.0, c = 0.0); y_types(::Rob) = Float64; y_state(::Rob, (; x)) = x.a
x_deriv(::Rob, (; x)) = (r1 = 0.04x.a; r2 = 1e4x.b * x.c; r3 = 3e7x.b^2; (a = -r1 + r2, b = r1 - r2 - r3, c = r3))
sim = Simulation(Rob(); Δt_frame = 1//1, h_min = 1//10^9, algorithm = BS3(; reltol = 1e-4, abstol = 1e-8))
init!(sim; log = false, trace = false); run!(sim; t_end = 1.0)
for T in (40.0, 1000.0, 10000.0)
    init!(sim; log = false, trace = false); t = @elapsed run!(sim; t_end = T)
    @printf("robertson T=%g BS3: %.2f s  a=%.12f\n", T, t, state(sim, "").a)
end
