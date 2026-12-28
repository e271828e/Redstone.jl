# ns a warm `BS3` step: with history (orbit), after a tick each (ticked), and with many rejections (relay-like flow).
using Redstone, StaticArrays
import Redstone: AbstractComponent, Absolute, BS3, Group, Model, init!, step!, set, x_init, x_deriv, y_types, y_state, s_init, s_update
struct Orbit <: AbstractComponent end
x_init(::Orbit) = (r = SVector(0.4, 0.0), v = SVector(0.0, 2.0)); y_types(::Orbit) = (rx = Float64,)
y_state(::Orbit, (; x)) = (rx = x.r[1],)
x_deriv(::Orbit, (; x)) = (r = x.v, v = -x.r / sqrt(x.r[1]^2 + x.r[2]^2)^3)
struct Kinked <: AbstractComponent end
x_init(::Kinked) = (q = 1.0, v = 0.0); y_types(::Kinked) = (q = Float64,); y_state(::Kinked, (; x)) = (q = x.q,)
x_deriv(::Kinked, (; x)) = (q = x.v, v = -x.q - 40 * max(0.0, abs(x.q) - 0.5) * sign(x.q))
struct Tick <: AbstractComponent end
s_init(::Tick) = (n = 0,); y_types(::Tick) = (n = Int,); y_state(::Tick, (; s)) = (n = s.n,); s_update(::Tick, (; s)) = (n = s.n + 1,)
rows = (("history", () -> Model(Group((; o = Orbit())); h_max = 1, algorithm = BS3(reltol = 1e-6))),
        ("ticked", () -> Model(Group((; o = Orbit(), a = Tick()); sample_times = (; a = Absolute(1//500))); h_max = 1, algorithm = BS3())),
        ("kinked", () -> Model(Group((; o = Kinked())); h_max = 1, algorithm = BS3(reltol = 1e-3))))
advance!(m, n) = for _ in 1:n; step!(m); end
for (name, build) in rows
    m = build(); init!(m, set()); advance!(m, 200)
    best = minimum(1:15) do _; init!(m, set()); GC.gc(false); 1e9 * (@elapsed advance!(m, 20_000)) / 20_000; end
    println("DATA ", name, " ", round(best; digits = 2), " t_end ", m.exec.clock.t)
end
