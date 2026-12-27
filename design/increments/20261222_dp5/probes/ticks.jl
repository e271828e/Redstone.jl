# Steps and end error under ticks, by today's rule and the shortened step's, and what an attempt allocates.
include(joinpath(ARGS[1], "test/repl.jl"))
import Redstone: DP5, LinearizeDual, ServiceDual
struct Osc <: AbstractComponent end
Redstone.x_init(::Osc) = (q = 1.0, v = 0.0)
Redstone.y_types(::Osc) = (q = Float64,)
Redstone.y_state(::Osc, (; x)) = (q = x.q,)
Redstone.x_deriv(::Osc, (; x)) = (q = x.v, v = -x.q)
s2(x) = round(x; sigdigits = 3)
function go(A, tol, tick)
    sim = Simulation(Group((; o = Osc(), a = TickCounter()); sample_times = (; a = Absolute(tick))); h_max = 10, algorithm = A(reltol = tol, abstol = tol / 1000))
    init!(sim, set()); run!(sim; t_end = 60.0)
    length(series(sim, reads()).t) - 1, s2(abs(state(sim, "o").q - cos(60.0)))
end
for tol in (1e-3, 1e-6, 1e-9), tick in (1//10, 3//10, 1//1, 5//1), A in (BS3, DP5)
    Redstone.SCALED[] = false; a = go(A, tol, tick); Redstone.SCALED[] = true; b = go(A, tol, tick); Redstone.SCALED[] = false
    println(A, " tol ", tol, " tick ", tick, "  steps/error today ", a, "  scaled ", b)
end
function alloc(T)
    model = Model(Osc(), T; h_max = 1, algorithm = DP5(reltol = 1e-6))
    init!(model, set()); step!(model); step!(model)
    st = model.stepper; h = oftype(model.exec.clock.t, 0.01); x̂ = similar(model.exec.xbuf); ẋ = copy(model.exec.ẋbuf)
    f(st, model, h) = (attempt!(st, model, h); nothing); g(st, x̂, ẋ, h) = dense!(st, x̂, ẋ, 0.3, h)
    f(st, model, h); g(st, x̂, ẋ, h)
    (@allocated f(st, model, h)), (@allocated g(st, x̂, ẋ, h))
end
for T in (Float64, ServiceDual); println("allocations (attempt!, dense!) at ", T === Float64 ? "Float64" : "ServiceDual", ": ", alloc(T)); end
