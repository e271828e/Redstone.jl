# A Model at a Dual: the older report's pendulum (its dual.jl) and a nonlinear stiff relaxation, on the built method.
# `own`: central differences of the Float64 run at the same tolerance. `true`: differences of runs at 1e-12.
include("common.jl")
struct UsesTag end
struct Pend <: AbstractComponent; c::Float64; end
x_init(::Pend) = (θ = 0.0, ω = 0.0); u_types(::Pend) = (u = Float64,); y_types(::Pend) = (θ = Float64,); y_state(::Pend, (; x)) = (θ = x.θ,)
x_deriv(p::Pend, (; x, u)) = (θ = x.ω, ω = -9.81sin(x.θ) - p.c * x.ω + u.u)
struct Drag <: AbstractComponent; c::Float64; end      # stiff cubic drag
x_init(::Drag) = (θ = 0.0, ω = 0.0); u_types(::Drag) = (u = Float64,); y_types(::Drag) = (θ = Float64,); y_state(::Drag, (; x)) = (θ = x.θ,)
x_deriv(p::Drag, (; x, u)) = (θ = x.ω, ω = p.c * (cos(x.θ) - x.ω^3) + u.u)
const D = ForwardDiff.Dual{UsesTag,Float64,3}
sd(v, k) = D(v, ForwardDiff.Partials(ntuple(i -> Float64(i == k), 3)))
point(θ, ω, τ) = Redstone.combine(Redstone.at("c", set(x = (θ = θ, ω = ω))), set(u = (τ = τ,)))
root(c) = Group((; c); input_wires = ("τ" => "c/u",))
fly(c, T, alg, p) = (m = Model(root(c), T; Δt_base = 1//100, h_max = 1//100, h_min = proposes(alg) ? 1//10^9 : nothing, algorithm = alg); init!(m, p); fly!(m, 1.0); copy(m.executor.xbuf))
diffs(c, alg, p, h) = hcat([(e = (1:3 .== j) .* h; (fly(c, Float64, alg, point((p + e)...)) - fly(c, Float64, alg, point((p - e)...))) / 2h) for j in 1:3]...)
for (name, c, p) in (("pendulum c=500", Pend(500.0), [1.0, 0.0, 0.5]), ("cubic drag c=1e4", Drag(1e4), [0.2, 0.9, 0.5]))
    truth = diffs(c, Rodas5P(; reltol = 1e-12, abstol = 1e-14), p, 1e-5)
    for (an, alg) in (("fixed Rodas5P", Fixed(Rodas5P())), ("Rodas5P 1e-3", Rodas5P()), ("Rodas5P 1e-6", Rodas5P(; reltol = 1e-6, abstol = 1e-9)), ("BS3 1e-6", BS3(; reltol = 1e-6, abstol = 1e-9)))
        x = fly(c, D, alg, point(sd(p[1], 1), sd(p[2], 2), sd(p[3], 3)))
        J = [ForwardDiff.partials(x[i], j) for i in 1:2, j in 1:3]
        same = ForwardDiff.value.(x) == fly(c, Float64, alg, point(p...))
        g(A) = maximum(abs, (J - A) ./ max.(abs.(A), 1e-6))
        own = proposes(alg) ? NaN : g(diffs(c, alg, p, 1e-6))
        @printf("%-17s %-14s values identical %s | relative gap to its own run's differences %.1e | to the true partials %.1e\n", name, an, same, own, g(truth))
    end
end
