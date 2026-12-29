# The break-even of Rodas5P against BS3 on the plant of `../comparison/breakeven.jl`, in wall time, and the cost of a run at a
# `Dual`: julia --startup-file=no --project=<tree>/test breakeven_built.jl, on a quiet machine. About 1.5 min.
using Redstone, Printf
import Redstone: AbstractComponent, Model, BS3, Rodas5P, ServiceDual, x_init, s_init, u_types, y_types, y_state, x_deriv, s_update,
    Group, Absolute, build, init!, step!
struct Act <: AbstractComponent; λ::Float64; end
x_init(::Act) = 0.0; u_types(::Act) = Float64; y_types(::Act) = Float64; y_state(::Act, (; x)) = x
x_deriv(c::Act, (; x, u)) = c.λ * (u - x)
struct Lag <: AbstractComponent; a::Float64; end
x_init(::Lag) = 0.0; u_types(::Lag) = Float64; y_types(::Lag) = Float64; y_state(::Lag, (; x)) = x
x_deriv(c::Lag, (; x, u)) = c.a * (u - x - 0.1x^3)
struct PI <: AbstractComponent; T::Float64; end
s_init(::PI) = (i = 0.0,); u_types(::PI) = (v = Float64,); y_types(::PI) = Float64
y_state(::PI, (; s)) = s.i; s_update(c::PI, (; s, u)) = (i = s.i + 2c.T * (1.0 - u.v),)
function plant(n, λ, T)
    ks = (:act, ntuple(i -> Symbol(:l, i), n - 1)...)
    cs = (Act(λ), ntuple(i -> Lag(1.0 + i / n), n - 1)...)
    Group((; NamedTuple{ks}(cs)..., ctl = PI(Float64(T))); sample_times = (; ctl = Absolute(T)),
          local_wires = ("ctl/y" => "act/u", "act/y" => "l1/u", "l1/y" => "ctl/v", ntuple(i -> "l$i/y" => "l$(i + 1)/u", n - 2)...))
end
const T, SPAN = 1//100, 1
function cost(b, algorithm, S = Float64)
    m = Model(b, S; Δt_base = T, h_max = T, h_min = 1//10^10, algorithm)
    best, t0, runs = Inf, time(), 0
    while runs < 3 || time() - t0 < 0.2
        init!(m)
        best = min(best, @elapsed(while Redstone._seconds(m.executor.clock.t) < SPAN - 1e-9; step!(m; land_at = Float64(SPAN)); end)); runs += 1
    end
    1e6best / SPAN
end
println("µs per simulated second, and Rodas5P's gain over BS3")
for (tol, n, products) in ((1e-3, 4, (10, 20, 40, 80, 160)), (1e-3, 12, (40, 80, 160, 320)), (1e-3, 48, (80, 160, 320)),
                           (1e-6, 4, (80, 160, 320)), (1e-6, 12, (160, 320, 640)), (1e-6, 48, (320, 640))), λT in products
    b = build(plant(n, 100.0λT, T))
    bs, rod = cost(b, BS3(; reltol = tol, abstol = 1e-3tol)), cost(b, Rodas5P(; reltol = tol, abstol = 1e-3tol))
    @printf("tol=%.0e n=%2d λT=%3d  BS3 %8.1f  Rodas5P %8.1f  gain %5.2f\n", tol, n, λT, bs, rod, bs / rod); flush(stdout)
end
println("a run at ServiceDual over its Float64 twin, λT = 160, 1e-3")
for n in (4, 12, 48)
    b = build(plant(n, 16000.0, T))
    row = [cost(b, A(), S) for A in (BS3, Rodas5P), S in (Float64, ServiceDual)]
    @printf("n=%2d  BS3 %8.1f -> %8.1f (%4.1f)  Rodas5P %8.1f -> %8.1f (%4.1f)\n", n, row[1, 1], row[1, 2], row[1, 2] / row[1, 1], row[2, 1], row[2, 2], row[2, 2] / row[2, 1])
end
