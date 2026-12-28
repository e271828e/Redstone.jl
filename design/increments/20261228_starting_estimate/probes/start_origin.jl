# The same runs from an origin of 0 and from a Unix time, where `t + probe` can round onto
# `t`: the first proposal, the evaluations of the first step, and every step at the floor.
# A run worse from the Unix time is the estimate's fault only where the same run, given the
# first proposal it has from 0, is not. With the argument `ulp` the probe is lifted to the
# next float of the clock, which no step can end before.
include("est.jl")
if "ulp" in ARGS
    source = read(joinpath(pkgdir(Redstone), "src", "model.jl"), String)
    code = source[first(findfirst("@noinline function _start_stepper!", source)):end]
    code = code[1:last(findfirst("\nend\n", code))]
    old = "    _phase!(exec.cursor, :start)"
    @assert occursin(old, code)
    Redstone.eval(Meta.parse(replace(code, old => "    reach = max(reach, nextfloat(_seconds(t)) - _seconds(t))\n" * old)))
end
function go(f, x0, alg, bound, t0, horizon; first_proposal = Inf)
    m = Model(Group((; c = ODE((x, t) -> f(x, t - t0), x0))); h_max = bound, algorithm = alg)
    init!(m; t0); P.n = 0; P.on = true
    restore_stepper!(m.stepper, (first_proposal, 0.0))
    floors = 0; h1 = NaN; n1 = 0
    try
        while m.exec.clock.t < t0 + horizon
            step!(m; land_at = t0 + horizon); floors += m.floor_step == m.steps
            m.steps == 1 && (h1 = m.exec.clock.t - t0; n1 = P.n)
        end
        (; h1, n1, steps = m.steps, floors, err = "")
    catch e
        (; h1, n1, steps = m.steps, floors, err = string(nameof(typeof(e.cause))))
    finally P.on = false end
end
extra = [("rest, driven t^2", (x,t) -> SVector((t^2 - x[1])/0.3), SVector(0.0), 10.0), ("rest, driven sin 300t", (x,t) -> SVector((sin(300t) - x[1])/0.003), SVector(0.0), 0.3)]
worse = blamed = 0
for (an, alg) in (("BS3 1e-3", BS3()), ("DP5 1e-3", DP5()), ("BS3 1e-6", BS3(reltol = 1e-6, abstol = 1e-9)), ("DP5 1e-7", DP5(reltol = 1e-7, abstol = 1e-9))),
    bound in (1//100, 1//10, 1//1, 10//1, 100//1), (name, f, x0, horizon) in [PROBLEMS; extra]
    horizon = min(horizon, 2.0)
    near, far = go(f, x0, alg, bound, 0, horizon), go(f, x0, alg, bound, 1798000000, horizon)
    worse_than(a, b) = a.floors > b.floors || (a.err != "" && b.err == "") || !isfinite(a.h1)
    bad = worse_than(far, near)
    seeded = go(f, x0, alg, bound, 1798000000, horizon; first_proposal = near.h1)
    fault = bad && !worse_than(seeded, near)
    global worse += bad; global blamed += fault
    (bad || !(0.5 < far.h1 / near.h1 < 2)) && @printf "%s %-9s h_max %-6g %-22s from 0: h1 %.2g n1 %d steps %d floors %d %s | from Unix: h1 %.2g n1 %d steps %d floors %d %s\n" (fault ? "FAULT" : bad ? "clock" : "moved") an Float64(bound) name near.h1 near.n1 near.steps near.floors near.err far.h1 far.n1 far.steps far.floors far.err
end
println("worse from the Unix origin: $worse, of them by the estimate: $blamed")
