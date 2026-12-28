include("models.jl"); include("jac.jl")
using Printf
struct Robertson <: AbstractComponent end
x_init(::Robertson) = (y = SVector(1.0, 0.0, 0.0),); u_types(::Robertson) = (;); y_types(::Robertson) = (y = SVector{3,Float64},)
y_state(::Robertson, (; x)) = (y = x.y,)
function x_deriv(::Robertson, (; x))
    a, b, c = x.y
    r1, r2, r3 = 0.04a, 3e7 * b^2, 1e4 * b * c
    (y = SVector(-r1 + r3, r1 - r2 - r3, r2),)
end
struct Diode <: AbstractComponent end            # an RC node behind a diode law, 25 mV of scale
x_init(::Diode) = (v = 0.6,); u_types(::Diode) = (;); y_types(::Diode) = (v = Float64,)
y_state(::Diode, (; x)) = (v = x.v,); x_deriv(::Diode, (; x)) = (v = 1e6 * ((5.0 - x.v) / 1e3 - 1e-14 * expm1(x.v / 0.025)),)
settle(root, h, t) = (m = Model(build(root; activations = ACT); h_max = h); init!(m); while m.executor.clock.t < t; step!(m); end; m)
points = ["longitudinal" => probe_models()[1][2]().model, "rig" => rig_midrun().model, "rigid" => probe_models()[5][2]().model,
          "chain 32" => probe_models()[7][2]().model, "robertson" => settle(Robertson(), 1//2000, 0.4), "diode" => settle(Diode(), 1//10^7, 1e-4)]
println("largest relative error over the entries above 1e-12, and the largest absolute one over the largest entry")
@printf("%-26s", "rule"); foreach(((n, _),) -> @printf(" %19s", n), points); println()
for (rule, f!, rel, typ) in (("fwd √ε·max(|x|,1)", jacobian_fwd!, sqrt(eps()), 1.0), ("fwd √ε·max(|x|,1e-3)", jacobian_fwd!, sqrt(eps()), 1e-3), ("fwd √ε·max(|x|,1e-6)", jacobian_fwd!, sqrt(eps()), 1e-6),
                             ("fwd 1e-6·max(|x|,1)", jacobian_fwd!, 1e-6, 1.0), ("fwd 1e-10·max(|x|,1)", jacobian_fwd!, 1e-10, 1.0),
                             ("ctr ∛ε·max(|x|,1)", jacobian_ctr!, cbrt(eps()), 1.0), ("ctr ∛ε·max(|x|,1e-3)", jacobian_ctr!, cbrt(eps()), 1e-3))
    @printf("%-26s", rule)
    for (_, m) in points
        R = reference_A(m); n = size(R, 1); J = f!(zeros(n, n), m, zeros(n), zeros(n); rel, typ)
        @printf("   %8.1e %8.1e", maxrel(J, R), maxabs(J, R) / maximum(abs, R))
    end
    println()
end
println("robertson x = ", points[5][2].executor.xbuf, "  diode v = ", points[6][2].executor.xbuf)
