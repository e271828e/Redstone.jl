# A stiff plant under a ticking controller: when does ROS23 beat RK4 held at its
# stability limit? An actuator of rate λ is commanded by a PI law at each tick,
# and drives a body followed by slow lags, `n` states in all.
include("ros23.jl")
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
function run1(b, T, t_end; kw...)
    m = Model(b; Δt_frame = T, kw...); init!(m); N = round(Int, t_end / T)
    for k in 1:N; frame!(m, k); end
    best = Inf
    t0 = time(); r = 0                       # at least 3 runs, then more up to 0.3 s
    while r < 3 || time() - t0 < 0.3
        init!(m); t = @elapsed(for k in 1:N; frame!(m, k); end); best = min(best, t); r += 1
    end
    (best / t_end * 1e6, copy(m.exec.xbuf), m)
end
println("time per simulated second in µs, and the largest state error at the end")
for (T, t_end) in ((1//100, 2), (1//1, 10)), n in (4, 12, 48)
    for λ in (1e3, 1e4, 1e5, 1e6)
        T == 1 && n == 48 && λ == 1e6 && continue
        b = build(plant(n, λ, T))
        t_ref = run1(b, T, t_end; h_min = 1//10^10, algorithm = ROS23(; reltol = 1e-8, abstol = 1e-10))
        e(x) = maximum(abs, x - t_ref[2])
        rk = run1(b, T, t_end; h_max = rationalize(Int, 2.5 / λ; tol = 1e-12), algorithm = RK4())
        ad = run1(b, T, t_end; h_min = 1//10^10, algorithm = ROS23())
        fx = run1(b, T, t_end; h_max = min(T, 1//100), algorithm = ROS23(; fixed = true))
        @printf("tick %-5s n=%-3d λ=%.0e | RK4 at 2.5/λ %10.1f (%.0e) | ROS23 adaptive %8.1f (%.0e), %5.1f attempts a tick | ROS23 fixed, h ≤ 10 ms %8.1f (%.0e)\n",
                T == 1 ? "1 s" : "10 ms", n, λ, rk[1], e(rk[2]), ad[1], e(ad[2]), ad[3].exec.stepper.steps / (t_end / T), fx[1], e(fx[2]))
    end
end
