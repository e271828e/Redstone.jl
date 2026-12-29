# A lightly damped mode (350 rad/s, ζ = 0.02) kicked by a 1 Hz command through a lag of rate 1e4, 10 ms and 2 ms ticks.
# Amplitude ratio to the truth 0.2 to 0.5 s after the last kick, and the loose-tolerance route to a fixed form.
include("common.jl")
struct Mode <: AbstractComponent; end
x_init(::Mode) = (q = 0.0, v = 0.0, a = 0.0); u_types(::Mode) = Float64; y_types(::Mode) = Float64; y_state(::Mode, (; x)) = x.q
x_deriv(::Mode, (; x, u)) = (q = x.v, v = 350.0^2 * (x.a - x.q) - 2 * 0.02 * 350 * x.v, a = 1e4 * (u - x.a))
struct Cmd <: AbstractComponent; end
s_init(::Cmd) = (k = 0,); y_types(::Cmd) = Float64; y_state(::Cmd, (; s)) = s.k > 0 ? 1.0 : 0.0; s_update(::Cmd, (; s)) = (k = s.k + 1,)
rig(T) = Group((; c = Cmd(), p = Mode()); sample_times = (; c = R.Absolute(T)), local_wires = ("c/y" => "p/u",))
function trace(a, T)
    kw = proposes(a) ? (; h_min = 1//10^10) : (;)
    m = Model(rig(T); Δt_base = T, h_max = T, algorithm = a isa Fixed ? a : Counted(a), kw...); init!(m)
    xs = [(fly!(m, Float64(k * T)); copy(m.executor.xbuf)) for k in 1:round(Int, 1 // 2 / T)]; (xs, m.stepper.attempts / length(xs))
end
amp(xs, T) = maximum(hypot(x[1] - 1, x[2] / 350) for (k, x) in enumerate(xs) if 0.2 ≤ k * T)
for T in (1//100, 1//500)
    ref = trace(Rodas5P(; reltol = 1e-11, abstol = 1e-13), T)[1]
    for (n, a) in (("ROS23 1e-3", ROS23()), ("Rodas5P 1e-3", Rodas5P()), ("BS3 1e-3", BS3()), ("fixed ROS23", Fixed(ROS23())), ("fixed Rodas5P", Fixed(Rodas5P())),
                   ("Rodas5P(1.0, 1e6)", Rodas5P(; reltol = 1.0, abstol = 1e6)))
        (xs, per) = trace(a, T)
        @printf("tick %5.3f %-18s amplitude ratio %.3f, attempts a tick %.1f\n", T, n, amp(xs, T) / amp(ref, T), per)
    end
end
