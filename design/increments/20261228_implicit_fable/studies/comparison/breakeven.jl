# The break-even of Rodas5P against BS3 and RK4 on the 2026-12-16 plant, in wall time on a quiet machine, 10 ms ticks.
include("../comparison/common.jl")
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
    Group((; NamedTuple{ks}(cs)..., ctl = PI(Float64(T))); sample_times = (; ctl = R.Absolute(T)),
          local_wires = ("ctl/y" => "act/u", "act/y" => "l1/u", "l1/y" => "ctl/v", ntuple(i -> "l$i/y" => "l$(i + 1)/u", n - 2)...))
end
function run1(b, T, t_end, algorithm; h_max = T)
    kw = proposes(algorithm) ? (; h_min = 1//10^10) : (;)
    m = Model(b; Δt_base = T, h_max, algorithm = algorithm isa Fixed ? algorithm : Counted(algorithm), kw...)
    N = round(Int, t_end / T); best = Inf; t0 = time(); r = 0; n = 0
    while r < 3 || time() - t0 < 0.3
        init!(m); m.stepper.attempts = 0
        t = @elapsed(fly!(m, Float64(t_end))); best = min(best, t); r += 1; n = m.stepper.attempts
    end
    (us = best / t_end * 1e6, x = copy(m.executor.xbuf), per_tick = n / N)
end
println("µs per simulated second [attempts a tick], and Rodas5P's gain over each")
for tol in (1e-3, 1e-6), n in (4, 12, 48), λT in (tol == 1e-3 ? (10, 20, 40, 80, 160, 320) : (40, 160, 320))
    T, t_end, λ = 1//100, 2, 100.0λT
    b = build(plant(n, λ, T))
    rk = run1(b, T, t_end, RK4(); h_max = rationalize(Int, min(2.5 / λ, 0.01); tol = 1e-12))
    bs = run1(b, T, t_end, BS3(; reltol = tol, abstol = 1e-3tol))
    rod = run1(b, T, t_end, Rodas5P(; reltol = tol, abstol = 1e-3tol))
    @printf("tol=%.0e n=%2d λT=%3d  RK4 %8.1f [%5.1f]  BS3 %8.1f [%5.1f]  Rodas5P %8.1f [%5.1f]  over RK4 %5.2f  over BS3 %5.2f\n",
            tol, n, λT, rk.us, rk.per_tick, bs.us, bs.per_tick, rod.us, rod.per_tick, rk.us / rod.us, bs.us / rod.us)
    flush(stdout)
end
