include("common.jl")
struct Coupled <: AbstractComponent; rate::Float64; end      # the peer's fast mode that follows an oscillator
x_init(::Coupled) = SVector(1.0, 0.0, 1.0); y_types(::Coupled) = SVector{3,Float64}
y_state(::Coupled, (; x)) = x
x_deriv(c::Coupled, (; x)) = SVector(x[2], -x[1], -c.rate * (x[3] - x[1]))
for alg in (BS3(), BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-4, abstol = 1e-7), DP5(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-8, abstol = 1e-11)), rate in (50.0, 200.0), per in (1//50, 1//20, 1//10)
    n = [(f = fly(r, rig(Coupled(rate); tick = per), alg; h_max = 1, t_end = 20.0); (r, f.acc + f.rej, f.rej)) for r in (:now, :bounded, :simple)]
    @printf("coupled %5.0f tick %.2f %s %.0e  %s  bounded/now %.3f\n", rate, per, alg isa BS3 ? "BS3" : "DP5", alg.reltol, join(("$r $a/$j" for (r, a, j) in n), "  "), n[2][2] / n[1][2])
end
