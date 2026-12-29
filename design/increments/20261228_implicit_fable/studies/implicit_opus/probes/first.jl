using Redstone, ForwardDiff, StaticArrays, LinearAlgebra
import Redstone: Model, Simulation, init!, step!, run!, set, state, Rodas5P, DP5, RK4, BS3, AbstractComponent, x_init, x_deriv, y_state, y_types, evaluate!, attempt!, dense!, end_point, start_point, ServiceDual, series, reads, get_output
struct Wave <: AbstractComponent end
Redstone.x_init(::Wave) = 0.5
Redstone.y_types(::Wave) = Float64
Redstone.y_state(::Wave, (; x)) = x
Redstone.x_deriv(::Wave, (; x, t)) = x^2 * cos(t)
exact(t) = 1/(2-sin(t))
struct Kep <: AbstractComponent end
Redstone.x_init(::Kep) = (r = SVector(0.5, 0.0), v = SVector(0.0, sqrt(3.0)))
Redstone.y_types(::Kep) = (rx = Float64,)
Redstone.y_state(::Kep, (; x)) = (rx = x.r[1],)
Redstone.x_deriv(::Kep, (; x)) = (r = x.v, v = -x.r / sqrt(x.r[1]^2 + x.r[2]^2)^3)
# order with equal steps, by attempts by hand
function orders(C)
    ref = nothing
    function go(n)
        m = Model(C(); h_max=1, algorithm=Rodas5P()); init!(m)
        ex = m.executor; h = 1/n; mid = 0.0
        for k in 0:n-1
            ex.clock.t = k*h; m.fresh = false
            attempt!(m.stepper, m, h); 
            x̂ = similar(ex.xbuf); dense!(m.stepper, x̂, ex.ẋbuf, 0.4, h)
            k == n÷2 && (mid = (k*h+0.4h, copy(x̂)))
            copyto!(ex.xbuf, end_point(m.stepper))
        end
        copy(ex.xbuf), mid
    end
    go
end
g = orders(Wave)
errs = [abs(g(n)[1][1]-exact(1.0)) for n in (4,8,16,32)]; println("end ", errs, " orders ", log2.(errs[1:end-1]./errs[2:end]))
mids = [(r = g(n)[2]; abs(r[2][1]-exact(r[1]))) for n in (4,8,16,32)]; println("mid ", mids, " ", log2.(mids[1:end-1]./mids[2:end]))
g = orders(Kep); ref = g(512)[1]
errs = [norm(g(n)[1]-ref) for n in (8,16,32,64)]; println("kepler ", errs, " ", log2.(errs[1:end-1]./errs[2:end]))
s = Simulation(Kep(); h_max = 1, algorithm = Rodas5P(reltol=1e-8, abstol=1e-10)); init!(s); run!(s; t_end = 5.0); println(state(s, ""), length(series(s, reads(rx=get_output("", :rx))).t))
s = Simulation(Kep(); h_max = 1, algorithm = DP5(reltol=1e-10, abstol=1e-12)); init!(s); run!(s; t_end = 5.0); println(state(s, ""))
m = Model(Kep(); h_max=1, algorithm=Rodas5P(reltol=1e-6,abstol=1e-9)); init!(m); for _ in 1:3 step!(m) end; f(m)=@allocated step!(m); f(m); println("alloc ", f(m))
md = Model(Kep(), ServiceDual; h_max=1, algorithm=Rodas5P(reltol=1e-6,abstol=1e-9)); init!(md); md.executor.xbuf[1] = Redstone._seed(0.5,1,1:4); 
m = Model(Kep(); h_max=1, algorithm=Rodas5P(reltol=1e-6,abstol=1e-9)); init!(m)
for _ in 1:5 step!(md); step!(m) end; println(ForwardDiff.value.(md.executor.xbuf) == m.executor.xbuf, " ", ForwardDiff.partials.(md.executor.xbuf,1), " alloc ", f(md), " ", f(md))
