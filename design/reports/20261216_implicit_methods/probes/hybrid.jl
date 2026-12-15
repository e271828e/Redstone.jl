# The seam on a hybrid model: the Jacobian, the agreement with BS3, allocation,
# restore, and where a throw is located.
include("ros23.jl"); include("models.jl")
m = mk(ROS23()); init!(m, POINT); for k in 1:60; frame!(m, k); end
s = m.exec.stepper; jacobian!(s.J, s.twin, m.exec, m.exec.xbuf)
lin = linearize(m, taps(x = (a = get_state("p", :a), b = get_state("p", :b))))
println("mode ", R.modes(m, "p"), ", J == linearize's A: ", s.J == lin.A)
tight(alg) = (q = mk(alg); init!(q, POINT); for k in 1:60; frame!(q, k); end; q)
a, b = tight(ROS23(; reltol = 1e-8, abstol = 1e-10)), tight(BS3(; reltol = 1e-9, abstol = 1e-11))
println("ROS23 and BS3, both tight, differ by ", maximum(abs, a.exec.xbuf - b.exec.xbuf))
fa(m, k) = @allocated frame!(m, k)
println("a warm frame: ROS23 ", (fa(m, 61); fa(m, 62)), " B, BS3 ", (fa(b, 61); fa(b, 62)), " B")
g(s, m, tw, h) = (_attempt!(s, m, tw, h); @allocated _attempt!(s, m, tw, h))
println("one attempt with the second executor's type known: ", g(s, m, s.twin, 1e-4), " B")
m = mk(ROS23()); init!(m, POINT); for k in 1:62; frame!(m, k); end
ck = checkpoint(m); for k in 63:120; frame!(m, k); end
m2 = mk(ROS23()); init!(m2, POINT); restore!(m2, ck); for k in 63:120; frame!(m2, k); end
println("a restored run is bit-identical: ", m.exec.xbuf == m2.exec.xbuf)

struct Trip <: AbstractComponent end                    # a branch no Dual can take
x_init(::Trip) = 0.0; y_types(::Trip) = Float64; y_state(::Trip, (; x)) = x
only64(v::Float64) = v
x_deriv(::Trip, (; x)) = x > 0.5 ? 1.0 + 0 * only64(x) : 1.0 - 0 * x
q = Model(Trip(); Δt_frame = 1//10, algorithm = ROS23(; fixed = true)); init!(q)
try; for k in 1:10; frame!(q, k); end; println("no throw"); catch e
    println("a throw of `x_deriv` in the Jacobian pass reports: ", e.cursor, ", cause ", typeof(e.cause)); end
struct Never <: AbstractComponent end                   # never generic
x_init(::Never) = 0.0; y_types(::Never) = Float64; y_state(::Never, (; x)) = x; x_deriv(::Never, (; x)) = -only64(x)
q = Model(Never(); Δt_frame = 1//10, algorithm = ROS23(; fixed = true)); init!(q)
try; frame!(q, 1); catch e; println("a component that is not generic: ", typeof(e), ", cursor ", e.cursor, ", cause ", first(sprint(showerror, e.cause), 110)); end
