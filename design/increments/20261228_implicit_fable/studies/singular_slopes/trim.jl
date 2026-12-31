# Trim on the ground: the strut's compression z that balances the weight, with the velocity set to zero by the problem.
include("pre2.jl")
import Redstone: TrimProblem, trim!, reads, get_deriv, set, at
struct Gear{S} <: AbstractComponent; speed::S; end
Redstone.x_init(::Gear) = (z = 0.0, vx = 0.0, vz = 0.0)
Redstone.y_types(::Gear) = Float64
Redstone.y_state(::Gear, (; x)) = x.z
Redstone.x_deriv(c::Gear, (; x, t)) = (V = c.speed(SVector(x.vx, x.vz)); (z = x.vz, vx = -0.1V * x.vx, vz = -9.81 - 400x.z - 0.1V * x.vz))
for (name, s) in (("norm", norm), ("sqrt(u^2+w^2)", v -> sqrt(v[1]^2 + v[2]^2)), ("smooth", v -> sqrt(dot(v, v) + 1e-12)))
    m = Model(Gear(s); h_max = 1//100)
    p = TrimProblem(guess = (z = 0.0,), lower = (z = -1.0,), upper = (z = 1.0,), condition = d -> set(x = (z = d.z, vx = 0.0, vz = 0.0)),
        reads = reads(v̇z = get_deriv("", :vz)), residuals = (r, d) -> (lift = r.v̇z,), tolerances = (lift = 1e-9,))
    r = trim!(m, p); println("nansafe ", ForwardDiff.NANSAFE_MODE_ENABLED, "  ", name, ": converged ", r.converged, ", solution ", r.solution)
    show(stdout, MIME"text/plain"(), r); println()
end
