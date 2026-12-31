include("pre2.jl")
struct P <: AbstractComponent end
Redstone.x_init(::P) = (a = 0.0, b = 0.0, lag = 0.0)
Redstone.y_types(::P) = Float64
Redstone.y_state(::P, (; x)) = x.lag
Redstone.x_deriv(::P, (; x, t)) = (a = -x.a, b = -x.b, lag = (norm(SVector(x.a, x.b)) - x.lag) / 1e-2)
m = Model(P(); h_max = 1//10); init!(m)
l = linearize(m, taps(x = (a = Redstone.get_state("", :a), b = Redstone.get_state("", :b), lag = Redstone.get_state("", :lag)), u = (;), y = (;)))
println("nansafe ", ForwardDiff.NANSAFE_MODE_ENABLED, "  A = ", l.A)
