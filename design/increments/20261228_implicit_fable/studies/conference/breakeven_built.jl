# The break-even of Rodas5P against BS3 on the plant of `../comparison/breakeven.jl`, in wall time, and the cost of an attempt at a
# `Dual`: julia --startup-file=no --project=<tree>/test breakeven_built.jl, on a quiet machine. About a minute. The two methods take
# turns within a row, so a clock that drifts moves both. Over the first second the loop settles and the ticks kick the actuator hard,
# and over two half of them hardly move it, as in `../comparison/breakeven.out`. The sweep over two seconds runs twice.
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
# The same plant under a constant command. A `Dual` model freezes the discrete side, so a comparison of scalars needs none.
function still_plant(n, λ)
    ks = (:act, ntuple(i -> Symbol(:l, i), n - 1)...)
    Group((; NamedTuple{ks}((Act(λ), ntuple(i -> Lag(1.0 + i / n), n - 1)...))..., command = Redstone.Library.Constant(1.0));
          local_wires = ("command/y" => "act/u", "act/y" => "l1/u", ntuple(i -> "l$i/y" => "l$(i + 1)/u", n - 2)...))
end
const T = 1//100
function run_once!(m, t_end)
    init!(m)
    steps = 0
    seconds = @elapsed while Redstone._seconds(m.executor.clock.t) < t_end - 1e-9; step!(m; land_at = t_end); steps += 1; end
    seconds, steps
end
# The best of each model's runs to `t_end`, in µs per simulated second, the models taking turns for `span` seconds.
function costs(models, t_end; span = 0.5)
    foreach(m -> run_once!(m, t_end), models)
    best, t0 = fill(Inf, length(models)), time()
    while time() - t0 < span
        for (i, m) in pairs(models)
            best[i] = min(best[i], 1e6first(run_once!(m, t_end)) / t_end)
        end
    end
    best
end
adaptive(b, algorithm, S = Float64; kw...) = Model(b, S; h_max = T, h_min = 1//10^10, algorithm, kw...)
const ROWS = ((1e-3, 4, (20, 40, 80)), (1e-3, 12, (80, 160)), (1e-3, 48, (160, 320)),
              (1e-6, 4, (40, 80, 160)), (1e-6, 12, (160, 320)), (1e-6, 48, (640, 1280)))
for t_end in (1.0, 2.0, 2.0)
    println("over $t_end s: µs per simulated second, Rodas5P's gain over BS3, and the product where it is 1")
    for (tol, n, products) in ROWS
        gains = map(products) do λT
            b = build(plant(n, 100.0λT, T))
            models = [adaptive(b, A(; reltol = tol, abstol = 1e-3tol); Δt_base = T) for A in (BS3, Rodas5P)]
            (bs, rod), per_tick = costs(models, t_end), [last(run_once!(m, t_end)) * Float64(T) / t_end for m in models]
            @printf("tol=%.0e n=%2d λT=%4d  BS3 %8.1f [%5.1f steps a tick]  Rodas5P %8.1f [%5.1f]  gain %5.2f\n", tol, n, λT, bs, per_tick[1], rod, per_tick[2], bs / rod)
            bs / rod
        end
        k = something(findfirst(k -> gains[k] ≤ 1 ≤ gains[k + 1], 1:length(gains)-1), length(gains) - 1)
        x, y = log.(products[k:k+1]), log.(gains[k:k+1])
        @printf("    even at λT = %.0f\n", exp(x[1] - y[1] * (x[2] - x[1]) / (y[2] - y[1]))); flush(stdout)
    end
end
println("the time of an attempt at ServiceDual over one at Float64, the plant still, λT = 160, 1e-3")
for n in (4, 12, 48)
    b = build(still_plant(n, 16000.0))
    row = map((BS3, Rodas5P)) do A
        nominal, dual = adaptive(b, A()), adaptive(b, A(), ServiceDual)
        steps = last.(run_once!.((nominal, dual), 1.0))
        steps[1] == steps[2] || error("the two runs took $steps steps")
        costs([nominal, dual], 1.0)
    end
    @printf("n=%2d  BS3 %8.1f -> %8.1f (%4.1f)  Rodas5P %8.1f -> %8.1f (%4.1f)\n", n, row[1]..., row[1][2] / row[1][1], row[2]..., row[2][2] / row[2][1])
end
