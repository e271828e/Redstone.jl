# The older report's break-even plant (its breakeven.jl) under the built Rodas5P, its fixed form, ROS23, BS3 and RK4.
include("common.jl")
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
println("µs per simulated second (largest end error) [attempts a tick]")
for (T, t_end) in ((1//100, 2), (1//1, 10)), n in (4, 12, 48), λ in (1e3, 1e4, 1e5, 1e6)
    b = build(plant(n, λ, T))
    ref = run1(b, T, t_end, Rodas5P(; reltol = 1e-10, abstol = 1e-12)).x
    e(r) = @sprintf("%9.1f (%.0e) [%6.1f]", r.us, maximum(abs, r.x - ref), r.per_tick)
    rk = λ < 1e6 ? e(run1(b, T, t_end, RK4(); h_max = rationalize(Int, 2.5 / λ; tol = 1e-12))) : "-"
    bs = λ < 1e6 ? e(run1(b, T, t_end, BS3())) : "-"
    ros = e(run1(b, T, t_end, ROS23())); rod = e(run1(b, T, t_end, Rodas5P())); rodt = e(run1(b, T, t_end, Rodas5P(; reltol = 1e-6, abstol = 1e-9)))
    f5 = e(run1(b, T, t_end, Fixed(Rodas5P()); h_max = min(T, 1//100))); f2 = e(run1(b, T, t_end, Fixed(ROS23()); h_max = min(T, 1//100)))
    println("T=$(Float64(T)) n=$n λ=$λ λT=$(λ*T)\n   RK4 $rk\n   BS3 $bs\n   ROS23 $ros\n   Rodas5P $rod\n   Rodas5P 1e-6 $rodt\n   fixed Rodas5P $f5\n   fixed ROS23 $f2"); flush(stdout)
end
