# The method's order with a right and a wrong Jacobian, and the two interpolants.
include("ros23.jl")
import Redstone.Library: Fn
ord(es) = join(round.(log2.(es[1:end-1] ./ es[2:end]); digits = 2), ", ")
struct FollowT <: AbstractComponent end
x_init(::FollowT) = 1.0; y_types(::FollowT) = Float64; y_state(::FollowT, (; x)) = x
x_deriv(::FollowT, (; x, t)) = -x^2 + cos(5t)
ref = Model(FollowT(); Δt_frame = 1//1, h_max = 1//20000, algorithm = RK4()); init!(ref); frame!(ref, 1)
for dfdt in (true, false)
    es = map((20, 40, 80, 160)) do n
        q = Model(FollowT(); Δt_frame = 1//1, h_max = 1//n, algorithm = ROS23(; fixed = true, dfdt)); init!(q); frame!(q, 1)
        abs(q.exec.xbuf[1] - ref.exec.xbuf[1]) end
    println("explicit t, ∂ẋ/∂t ", dfdt ? "by difference" : "left at zero ", ": order ", ord(es))
end
struct Duo <: AbstractComponent end                     # stiff in a, a mild loop on b through f
x_init(::Duo) = (a = 1.0, b = 0.0); u_types(::Duo) = (u = Float64,); y_types(::Duo) = (b = Float64,); y_state(::Duo, (; x)) = (b = x.b,)
x_deriv(::Duo, (; x, u)) = (a = -1e5 * (x.a - cos(x.b)), b = x.a - 2u.u^2)
duo(f) = Group((; p = Duo(), f); local_wires = ("p/b" => "f/u", "f/y" => "p/u"))
plain, frozen = Fn{Float64}(identity), Freeze{Float64}()
ref = Model(duo(plain); Δt_frame = 1//1, h_min = 1//10^12, algorithm = ROS23(; reltol = 1e-11, abstol = 1e-13)); init!(ref); frame!(ref, 1)
for (name, f) in (("plain", plain), ("through Freeze", frozen))
    es = map((10, 20, 40, 80)) do n
        q = Model(duo(f); Δt_frame = 1//1, h_max = 1//n, algorithm = ROS23(; fixed = true)); init!(q); frame!(q, 1); abs(q.exec.xbuf[2] - ref.exec.xbuf[2]) end
    q = Model(duo(f); Δt_frame = 1//1, h_min = 1//10^9, algorithm = ROS23(; reltol = 1e-5, abstol = 1e-8)); init!(q); frame!(q, 1)
    println("stiff plant, mild loop ", name, ": order ", ord(es), ", adaptive attempts ", q.exec.stepper.steps)
end
struct Decay <: AbstractComponent; λ::Float64; end       # tracks cos(t), crosses 0.7 at acos(0.7)
x_init(::Decay) = 1.0; m_init(::Decay) = (tc = -1.0,); y_types(::Decay) = Float64; y_state(::Decay, (; x)) = x
x_deriv(c::Decay, (; x, t)) = -c.λ * (x - cos(t))
dg(::Decay, (; x, m)) = m.tc < 0 ? 0.7 - x : -1.0
dh(::Decay, (; t)) = (m = (tc = t,),)
state_events(::Decay) = (cross = StateEvent(dg, dh),)
for λ in (1e1, 1e3, 1e5, 1e7), hermite in (false, true)
    crossing = λ == 1e1 ? (r = Model(Decay(λ); Δt_frame = 1//1, h_max = 1//5000, algorithm = RK4()); init!(r); frame!(r, 1); R.modes(r, "").tc) :
          acos(0.7) + (1 / λ)                            # the lag of the slow manifold, to first order
    q = Model(Decay(λ); Δt_frame = 1//1, h_max = 1//10, algorithm = ROS23(; fixed = true, hermite)); init!(q); frame!(q, 1)
    @printf("t* at h = 0.1, λ = %.0e, %s: error %+.1e\n", λ, hermite ? "cubic Hermite     " : "method's quadratic", R.modes(q, "").tc - crossing)
end
