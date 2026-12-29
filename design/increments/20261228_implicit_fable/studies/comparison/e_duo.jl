# Where the default tolerance loses 28 tolerances on a smooth two-state model with an exact Jacobian.
include("common.jl"); using Logging
struct Duo <: AbstractComponent; g::Float64; λ::Float64; end
x_init(::Duo) = (a = 1.0, b = 0.0); y_types(::Duo) = (b = Float64,); y_state(::Duo, (; x)) = (b = x.b,)
x_deriv(c::Duo, (; x)) = (a = -c.λ * (x.a - cos(x.b)), b = c.g * (x.a - 2x.b^2))
function trace(p, a, h_max, T = 1//50)
    m = Model(Group((; p)); Δt_base = T, h_max, h_min = 1//10^12, algorithm = Counted(a)); init!(m)
    xs = [(fly!(m, Float64(k * T)); copy(m.executor.xbuf)) for k in 1:round(Int, 2 / T)]; (xs, m.stepper.attempts, m.stepper.rejected)
end
for λ in (1e2, 1e3, 1e4, 1e5, 1e6), g in (1.0, 5.0)
    p = Duo(g, λ); ref = trace(p, Rodas5P(; reltol = 1e-11, abstol = 1e-13), 1//50)[1]
    for (n, a) in (("Rodas5P", Rodas5P()), ("ROS23", ROS23()), ("BS3", BS3()), ("fixed Rodas5P", Fixed(Rodas5P())))
        n == "BS3" && λ > 1e5 && continue
        m, (xs, na, nr) = nothing, trace(p, a, 1//50)
        errs = [maximum(abs.(xs[k] .- ref[k]) ./ (1e-6 .+ 1e-3 .* abs.(ref[k]))) for k in eachindex(xs)]
        w, k = findmax(errs)
        @printf("λ=%.0e g=%.0f %-14s worst %8.3g tol at t=%.2f (state %s), at the end %.2g; attempts %d rejected %d\n", λ, g, n, w, k / 50, string(abs.(xs[k] .- ref[k])), errs[end], na, nr)
    end
end
