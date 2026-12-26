# Today's shaping rule and floor test toward a distance that may be infinite, and whether the
# origin's clock depends on the unit.
# From the repo's root: julia --project=test <this file>
using Redstone
import Redstone: Model, BS3, Group, _shaped, _at_floor, _origin_clock, _grid_integers, _instant, AbstractComponent, x_init, x_deriv
struct Decay <: AbstractComponent end
x_init(::Decay) = (q = 1.0,); x_deriv(::Decay, (; x)) = (q = -x.q,)
m = Model(Group((; c = Decay())); Δt_frame = 1000, h_max = 1//2, h_min = 1//10^6, algorithm = BS3())
for p in (0.1, 3.0, Inf), limit in (1000.0, 1e15, Inf)
    println("proposal ", p, " toward ", limit, ": h = ", _shaped(m, p, 0.0, limit), "  at the floor (h = 1e-6): ", _at_floor(m, 1e-6, 0.0, limit))
end
# does boundary zero's clock depend on the unit?
for t0 in (0//1, 3//10, Rational{Int}(1.7980000001e9)), unit in (1//1000, 1//7, 1000//1)
    print(_instant(_grid_integers(t0, unit)..., 0) === _origin_clock(t0) ? "same " : "DIFFERS ")
end
println()
