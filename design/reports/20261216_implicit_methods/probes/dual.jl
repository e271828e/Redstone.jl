# An implicit method under a `Model` at a `Dual`, through a second executor at a
# nested `Dual`.
include("ros23.jl")
using Redstone: at, combine
struct UsesTag end
struct Pend <: AbstractComponent end
x_init(::Pend) = (θ = 0.0, ω = 0.0); u_types(::Pend) = (u = Float64,); y_types(::Pend) = (θ = Float64,); y_state(::Pend, (; x)) = (θ = x.θ,)
x_deriv(::Pend, (; x, u)) = (θ = x.ω, ω = -9.81sin(x.θ) - 500.0x.ω + u.u)
root(c) = Group((; c); input_wires = ("τ" => "c/u",))
const D = ForwardDiff.Dual{UsesTag,Float64,3}
seed(v, k) = D(v, ForwardDiff.Partials(ntuple(i -> Float64(i == k), 3)))
point(θ, ω, τ) = combine(at("c", set(x = (θ = θ, ω = ω))), set(u = (τ = τ,)))
fly(T, alg, p) = (m = Model(root(Pend()), T; Δt_frame = 1//100, h_min = proposes(alg) ? 1//10^9 : nothing, algorithm = alg); init!(m, p); for k in 1:100; frame!(m, k); end; m)
for alg in (ROS23(; fixed = true), ROS23())
    try
        d = fly(D, alg, point(seed(1.0, 1), seed(0.0, 2), seed(0.5, 3))); n = fly(Float64, alg, point(1.0, 0.0, 0.5))
        println(alg.fixed ? "fixed" : "adaptive", ": values bit-identical to the Float64 run: ", ForwardDiff.value.(d.exec.xbuf) == n.exec.xbuf)
        J = [ForwardDiff.partials(d.exec.xbuf[i], j) for i in 1:2, j in 1:3]; p = [1.0, 0.0, 0.5]
        F = hcat([(h = 1e-6; e = (1:3 .== j) .* h; (fly(Float64, alg, point((p + e)...)).exec.xbuf - fly(Float64, alg, point((p - e)...)).exec.xbuf) / 2h) for j in 1:3]...)
        println("  partials against central differences, largest gap: ", maximum(abs, J - F))
    catch e; println(alg.fixed ? "fixed" : "adaptive", " fails: ", first(sprint(showerror, e), 400)); end
end
w = Group((; s = Source(cos), p = Pend()); local_wires = ("s/y" => "p/u",))
DD = ForwardDiff.Dual{JacTag,D,2}
println("Source at the nested scalar: ", try; build(w; activations = (Float64, DD)); "builds"; catch e; first(sprint(showerror, e), 300); end)
