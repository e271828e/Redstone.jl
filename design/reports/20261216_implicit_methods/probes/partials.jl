# Where the Dual sweep loses partials, what it costs, and how to find it.
include("ros23.jl")
import Redstone: LinearizeDual
import Redstone.Library: Constant, Step, Sequence, Relay, Comparator, Fn
const FD = ForwardDiff
line(f) = try; f(); catch e; first(split(sprint(showerror, e), '\n')[end > 1 ? 2 : 1], 150); end
struct Flow2 <: AbstractComponent; k::Float64; end
x_init(::Flow2) = 1.0; u_types(::Flow2) = (u = Float64,); y_types(::Flow2) = (y = Float64,); y_state(::Flow2, (; x)) = (y = x,)
x_deriv(c::Flow2, (; u)) = -c.k * (u.u - 0.5)
around(k, f) = Group((; p = Flow2(k), f); local_wires = ("p/y" => "f/u", "f/y" => "p/u"))
hidden = Fn{Float64}(u -> FD.value(u))
println("-- a loop of rate 1e4 closed through a block")
for (name, f) in (("plain Fn", Fn{Float64}(identity)), ("Freeze", Freeze{Float64}()), ("strip hidden in an Fn", hidden))
    q = Model(around(1e4, f); Δt_frame = 1//1, h_min = 1//10^9, algorithm = ROS23()); init!(q); frame!(q, 1); frame!(q, 2)
    w = Model(around(1e4, f); Δt_frame = 1//100, algorithm = ROS23(; fixed = true)); init!(w)
    r = try; for k in 1:100; frame!(w, k); end; "x = $(w.exec.xbuf[1])"; catch e; "throws $(typeof(e.cause).name.name)"; end
    println(rpad(name, 22), " J = ", q.exec.stepper.J[1], ", ", q.exec.stepper.steps, " adaptive attempts in 2 s; fixed h = 10 ms: ", r)
end
struct P1 <: AbstractComponent; end
x_init(::P1) = 1.0; u_types(::P1) = Float64; y_types(::P1) = Float64; y_state(::P1, (; x)) = x
x_deriv(::P1, (; x, u)) = -1e5 * (x - u)
wire(s, p) = Group((; s, p); local_wires = ("s/y" => "p/u",))
println("-- a lag of rate 1e5 driven by Source(cos), 1 s")
for dfdt in (true, false)
    q = Model(wire(Source(cos), P1()); Δt_frame = 1//1, h_min = 1//10^9, algorithm = ROS23(; dfdt)); init!(q); frame!(q, 1)
    println("∂ẋ/∂t ", dfdt ? "by difference" : "left at zero ", ": ", q.exec.stepper.steps, " attempts")
end
struct WSource{V,F} <: AbstractComponent; f::F; end        # `Source` without its pin
WSource(f) = WSource{Float64,typeof(f)}(f)
x_init(::WSource) = nothing; y_types(::WSource{V}) where {V} = V; y_state(c::WSource, (; t)) = c.f(t)
struct PinIn <: AbstractComponent end
x_init(::PinIn) = 0.0; u_types(::PinIn) = Pinned{Float64}; y_types(::PinIn) = Float64; y_state(::PinIn, (; x)) = x; x_deriv(::PinIn, (; x, u)) = u - x
println("-- Source, pinned as shipped and walking")
for (name, src) in (("pinned", Source(cos)), ("walking", WSource(cos)))
    m = Model(wire(src, P1()); Δt_frame = 1//1, algorithm = RK4(), h_max = 1//10); init!(m; t0 = 1//2)
    D = FD.Dual{JacTag,Float64,1}; dep = m.deployment; e = R.compile(dep.build, R.activation(dep.build, D), dep.schedule; algorithm = RK4())
    e.xbuf[1] = D(m.exec.xbuf[1]); e.clock.t = D(0.5, FD.Partials((1.0,))); evaluate!(e)
    println(rpad(name, 8), " linearize's A = ", linearize(m, taps(x = (x = get_state("p"),))).A[1], ", ∂ẋ/∂t from a seeded clock = ", FD.partials(e.ẋbuf[1], 1), ", exact ", -1e5sin(0.5))
end
only64(t::Float64) = cos(t)
println("walking into a Pinned entry: ", line(() -> (build(wire(WSource(cos), PinIn())); "accepted")))
println("walking over a Float64-only f, at a Dual: ", line(() -> (build(wire(WSource(only64), P1()); activations = (Float64, LinearizeDual)); "accepted")))
println("-- the static check: a pinned output whose stage can read continuous state or a walking input")
pinned(P) = P isa Type && P <: Pinned
named(c, f, n) = (d = f(c); d isa NamedTuple ? d : NamedTuple{(n,)}((d,)))
function strips(b)
    out = String[]
    for (ci, c) in enumerate(b.structure.components)
        c.tier === R.CONTINUOUS || continue
        ys, us, hasx = named(c.instance, y_types, :y), named(c.instance, u_types, :u), x_init(c.instance) !== nothing
        feeds = any(n -> !pinned(us[n]), R.feedthrough_faces(c.instance, c.tier))
        p = b.outputs.components[ci]
        append!(out, ["$(c.path)/$n" for n in p.stage1 if pinned(ys[n]) && hasx])
        append!(out, ["$(c.path)/$n" for n in p.stage2 if pinned(ys[n]) && (hasx || feeds)])
    end
    out
end
for (name, g) in (("Freeze", around(1.0, Freeze{Float64}())), ("hidden strip", around(1.0, hidden)), ("Source", wire(Source(cos), P1())),
                  ("Constant", wire(Constant(1.0), P1())), ("Step", wire(Step(; t_step = 0.5), P1())),
                  ("Sequence", wire(Sequence(; times = [0.1], values = [0.0, 1.0]), P1())),
                  ("Relay", around(1.0, Relay(; lower = -1.0, upper = 1.0))),
                  ("Comparator", Group((; p = Flow2(1.0), f = Comparator(; threshold = 0.2)); local_wires = ("p/y" => "f/u",), input_wires = ("u" => "p/u",))))
    println(rpad(name, 13), strips(build(g)))
end
println("-- J*v against a difference of ẋ along v = (1, …)")
for (name, g) in (("Freeze", around(1.0, Freeze{Float64}())), ("hidden strip", around(1.0, hidden)), ("Source", wire(Source(cos), P1())))
    m = Model(g; Δt_frame = 1//1, h_min = 1//10^9, algorithm = ROS23()); init!(m); frame!(m, 1)
    e, s = m.exec, m.exec.stepper; x = copy(e.xbuf); jacobian!(s.J, s.twin, e, x)
    evaluate!(e); f0 = copy(e.ẋbuf); e.xbuf .+= 1e-7; evaluate!(e); d = (e.ẋbuf .- f0) ./ 1e-7
    println(rpad(name, 13), "J*v = ", s.J * ones(length(x)), ", difference = ", round.(d; sigdigits = 5))
end
