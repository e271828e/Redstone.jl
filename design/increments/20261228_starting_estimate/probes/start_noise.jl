# Why `DP5` at 1e-7 fails a lag driven by `sin 300t` from a Unix time: the estimate and its
# quotient against the run from 0, then the error test, whose stages read a rounded clock.
include("est.jl")
const U = 1798000000
alg = DP5(reltol = 1e-7, abstol = 1e-9)
mk(t0) = (m = Model(Group((; c = ODE((x, t) -> SVector((sin(300(t - t0)) - x[1]) / 0.003), SVector(0.0)))); h_max = 1//100, algorithm = alg); init!(m; t0); m)
for t0 in (0, U)
    m = mk(t0); s = m.stepper; t = m.exec.clock.t
    Redstone._start_stepper!(m, Inf, Inf); p = propose(s)
    ulp = max(1e-8, eps(Float64(t0))); m.exec.clock.t = t + ulp; m.exec.xbuf .= 0; evaluate!(m); q = m.exec.ẋbuf[1] / ulp
    println("t0 $t0: proposal $p, quotient $q for 1e5")
    m = mk(t0); s = m.stepper; h = p
    for a in 1:9
        restore_stepper!(s, (h, 0.0)); m.exec.xbuf .= 0; m.exec.clock.t = Float64(t0)
        ok = attempt!(s, m, h); e = Redstone._scaled_error(s, h); println("  h ", h, " scaled error ", e, " ", ok); ok && break
        h = propose(s)
    end
end
e(h, t0) = (m = mk(t0); restore_stepper!(m.stepper, (h, 0.0)); attempt!(m.stepper, m, h); Redstone._scaled_error(m.stepper, h))
hs = 1.9e-4 .* (1 .+ (0:199) ./ 2000)
for t0 in (0, U); es = [e(h, t0) for h in hs]; println("t0 $t0, 200 lengths from 1.9e-4 to 2.1e-4 s: scaled error ", extrema(es), ", passing ", count(<(1), es)); end
for h in (1e-4, 3e-5, 1e-5, 3e-6); es = [e(h * (1 + k/2000), U) for k in 0:199]; println("Unix h ", h, " scaled error ", extrema(es), " passing ", count(<(1), es), "; from 0 ", e(h, 0)); end
# item 1: no instant within 10 ulps changes the estimate from a Unix time
let base = nothing
    for k in 0:10
        m = mk(U); Redstone._start_stepper!(m, Inf, k == 0 ? Inf : nextfloat(Float64(U), k)); k == 0 ? (base = propose(m.stepper)) : (propose(m.stepper) === base || println("CUT at $k"))
    end
    println("instants 1 to 10 ulps past the start leave the estimate at ", base)
end
