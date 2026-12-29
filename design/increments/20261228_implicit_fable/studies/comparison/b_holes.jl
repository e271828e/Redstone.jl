# Holes: the older report's loops, a mild loop, R8's rule against the library, a J·v check, all on the built method.
include("common.jl")
import Redstone.Library: Constant, Step, Sequence, Relay, Comparator
using Logging
quiet(f) = with_logger(f, NullLogger())
kinds(d) = [(nameof(typeof(w)), w.path, w.port) for w in warnings(d)]
struct Flow2 <: AbstractComponent; k::Float64; end
x_init(::Flow2) = 1.0; u_types(::Flow2) = (u = Float64,); y_types(::Flow2) = (y = Float64,); y_state(::Flow2, (; x)) = (y = x,)
x_deriv(c::Flow2, (; u)) = -c.k * (u.u - 0.5)
around(k, f) = Group((; p = Flow2(k), f); local_wires = ("p/y" => "f/u", "f/y" => "p/u"))
plain = Fn{Float64}(identity); hidden = Fn{Float64}(u -> ForwardDiff.value(u)); frozen = Freeze{Float64}()
println("-- a stiff loop of rate 1e4 closed through a block, 2 s, one tick a second")
for (name, f) in (("plain", plain), ("Freeze", frozen), ("hidden strip", hidden)), (an, a) in (("Rodas5P", Rodas5P()), ("fixed Rodas5P", Fixed(Rodas5P())), ("fixed ROS23", Fixed(ROS23())))
    quiet() do
        kw = proposes(a) ? (; h_max = 1//1, h_min = 1//10^9) : (; h_max = 1//100)
        m = Model(around(1e4, f); Δt_base = 1//1, algorithm = a isa Fixed ? a : Counted(a), kw...); init!(m)
        r = try; fly!(m, 2.0); "x = $(m.executor.xbuf[1]), $(m.stepper.attempts) attempts"; catch e; "throws $(nameof(typeof(e.cause)))"; end
        println(rpad(name, 13), rpad(an, 14), r, "  deployment warns ", kinds(m.deployment))
    end
end
println("-- a stiff plant with a coupling that is not stiff through the block (error in tolerances over 200 instants, attempts)")
struct Duo <: AbstractComponent; g::Float64; end
x_init(::Duo) = (a = 1.0, b = 0.0); u_types(::Duo) = (u = Float64,); y_types(::Duo) = (b = Float64,); y_state(::Duo, (; x)) = (b = x.b,)
x_deriv(c::Duo, (; x, u)) = (a = -1e5 * (x.a - cos(x.b)), b = c.g * (x.a - 2u.u^2))
# two inertias on a stiff spring; the drag torque's speed goes through the block
struct Shaft <: AbstractComponent; end
x_init(::Shaft) = (w1 = 0.0, tw = 0.0, w2 = 0.0, i = 0.0); u_types(::Shaft) = (u = Float64,); y_types(::Shaft) = (w = Float64,); y_state(::Shaft, (; x)) = (w = x.w2,)
x_deriv(::Shaft, (; x, u, t)) = (w1 = 50x.i - 2e4x.tw - 20(x.w1 - x.w2), tw = x.w1 - x.w2, w2 = 1e4x.tw + 10(x.w1 - x.w2) - 5u.u * abs(u.u), i = 1e4 * (sin(6t) - x.i - 0.1x.w1))
loop(p, f, o) = Group((; p, f); local_wires = ("p/$o" => "f/u", "f/y" => "p/u"))
function trace(g, a)
    m = quiet(() -> Model(g; Δt_base = 1//50, h_max = 1//50, h_min = 1//10^12, algorithm = Counted(a))); init!(m)
    xs = [(fly!(m, Float64(k // 50)); copy(m.executor.xbuf)) for k in 1:100]; (xs, m.stepper.attempts)
end
for (pn, p, o) in (("Duo", Duo(1.0), "b"), ("Duo g=20", Duo(20.0), "b"), ("Shaft", Shaft(), "w"))
    ref = trace(loop(p, plain, o), Rodas5P(; reltol = 1e-11, abstol = 1e-13))[1]
    peak = [maximum(abs(x[i]) for x in ref) for i in eachindex(ref[1])]
    for tol in (1e-3, 1e-6), (an, A) in (("Rodas5P", Rodas5P), ("ROS23", ROS23)), (fn, f) in (("plain", plain), ("hidden", hidden))
        tol == 1e-6 && an == "ROS23" && pn == "Shaft" && continue
        (xs, n) = trace(loop(p, f, o), A(; reltol = tol, abstol = tol * 1e-3))
        err = maximum(abs(xs[k][i] - ref[k][i]) / (tol * 1e-3 + tol * peak[i]) for k in eachindex(xs), i in eachindex(peak))
        @printf("%-9s %.0e %-8s %-7s error %9.3g  attempts %d\n", pn, tol, an, fn, err, n)
    end
end
println("-- R8 against the library, each block alone in a loop")
wire(s, p) = Group((; s, p); local_wires = ("s/y" => "p/u",))
struct P1 <: AbstractComponent; end
x_init(::P1) = 1.0; u_types(::P1) = Float64; y_types(::P1) = Float64; y_state(::P1, (; x)) = x; x_deriv(::P1, (; x, u)) = -1e5 * (x - u)
# a table that pins its input as well: the build refuses a walking producer, so nothing is lost there
struct PinTable <: AbstractComponent end
x_init(::PinTable) = nothing; u_types(::PinTable) = Pinned{Float64}; y_types(::PinTable) = Pinned{Float64}; y_feedthrough(::PinTable, (; u)) = 2u
for (name, g) in (("Freeze", around(1.0, frozen)), ("hidden strip", around(1.0, hidden)), ("Source", wire(Source(cos), P1())),
                  ("Constant", wire(Constant(1.0), P1())), ("Step", wire(Step(; t_step = 0.5), P1())),
                  ("Sequence", wire(Sequence(; times = [0.1], values = [0.0, 1.0]), P1())),
                  ("Relay", around(1.0, Relay(; lower = -1.0, upper = 1.0))),
                  ("Comparator", Group((; p = Flow2(1.0), f = Comparator(; threshold = 0.2)); local_wires = ("p/y" => "f/u",), input_wires = ("u" => "p/u",))),
                  ("pinned in, pinned out", Group((; s = Constant(1.0), f = PinTable(), p = P1()); local_wires = ("s/y" => "f/u", "f/y" => "p/u"))))
    println(rpad(name, 22), try quiet(() -> kinds(Deployment(g; h_max = 1//1, algorithm = Rodas5P()))) catch e; first(sprint(showerror, e), 300) end)
end
println("-- J·v against one difference of ẋ along v")
for (name, g) in (("plain", loop(Shaft(), plain, "w")), ("Freeze", loop(Shaft(), frozen, "w")), ("hidden", loop(Shaft(), hidden, "w")), ("hidden Duo", loop(Duo(1.0), hidden, "b")))
    m = quiet(() -> Model(g; Δt_base = 1//1, h_max = 1//1, algorithm = Rodas5P())); init!(m); fly!(m, 1.0)
    e = m.executor; J = state_jacobian!(m.stepper.jacobian, e); x = copy(e.xbuf); evaluate!(m); f0 = copy(e.ẋbuf)
    v = [1.0 + 0.1i for i in eachindex(x)] .* max.(abs.(x), 1e-3); ε = 1e-7
    e.xbuf .= x .+ ε .* v; evaluate!(m); d = (e.ẋbuf .- f0) ./ ε; e.xbuf .= x; evaluate!(m)
    println(rpad(name, 11), "J·v = ", round.(J * v; sigdigits = 4), "  difference = ", round.(d; sigdigits = 4))
end
