# The cost of one fixed step against RK4's, by the number of states, on a ring of
# one-state nonlinear lags. With arguments `RK4|ROS23 n`, the time from the model
# to its first frame in a fresh process.
include("ros23.jl")
struct Lag <: AbstractComponent; a::Float64; end
x_init(::Lag) = 0.1; u_types(::Lag) = Float64; y_types(::Lag) = Float64; y_state(::Lag, (; x)) = x
x_deriv(c::Lag, (; x, u)) = c.a * (u - x - 0.1x^3)
function ring(n)
    ks = ntuple(i -> Symbol(:l, i), n)
    Group(NamedTuple{ks}(ntuple(i -> Lag(1.0 + i / n), n)); local_wires = ntuple(i -> "l$i/y" => "l$(mod1(i + 1, n))/u", n))
end
made(b, alg) = (m = Model(b; Δt_frame = 1//10, h_max = 1//1000, algorithm = alg); init!(m); frame!(m, 1); m)
if length(ARGS) == 2
    root = build(ring(parse(Int, ARGS[2]))); alg = ARGS[1] == "RK4" ? RK4() : ROS23(; fixed = true)
    t = @elapsed made(root, alg)
    @printf("fresh process, n = %s, %s: model, init! and first frame %.2f s\n", ARGS[2], ARGS[1], t)
else
    for n in (4, 12, 24, 48)
        ringed = build(ring(n))
        us(m) = minimum(@elapsed(frame!(m, k)) for k in 2:400) / 100 * 1e6
        rk, ro = made(ringed, RK4()), made(ringed, ROS23(; fixed = true)); a, c = us(rk), us(ro); s = ro.exec.stepper
        j = minimum(@elapsed(for _ in 1:100; jacobian!(s.J, s.twin, ro.exec, s.x₀); end) for _ in 1:200) / 100 * 1e6
        l = minimum(@elapsed(for _ in 1:100; copyto!(s.W, s.J); for i in 1:n; s.W[i,i] += 1e3; end; plu!(s.W, s.p); end) for _ in 1:200) / 100 * 1e6
        @printf("n = %-3d RK4 %.3f µs a step, ROS23 %.2f µs, ratio %.0f; its Jacobian %.2f µs, its LU %.2f µs\n", n, a, c, c / a, j, l)
    end
end
