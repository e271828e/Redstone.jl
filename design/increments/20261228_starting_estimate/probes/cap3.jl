include("cap_defs.jl")
function one(tag, c, alg, hm; hor = 10.0, kw...)
    for cap in (false, true)
        CAP[] = cap
        out = try
            m = Model(c; h_max = hm, algorithm = alg, kw...); init!(m); P.n = 0; P.reach = 0.0; P.on = true
            step!(m); s = @sprintf("est %9.3g first step %9.3g evals %2d reach %8.3g", EST[], m.exec.clock.t, P.n, P.reach)
            m = Model(c; h_max = hm, algorithm = alg, kw...); init!(m)
            while m.exec.clock.t < hor - 1e-9; step!(m; land_at = hor); end
            s * " | steps to $hor s: $(m.steps)"
        catch e; "THROWS " * string(nameof(typeof(e isa StepError ? e.cause : e))); end
        P.on = false
        @printf "  %-34s cap %-5s %s\n" tag cap out
    end
end
sw = ODE((x,t) -> SVector(x[1] > 0 ? -1.0 : 0.0), SVector(0.0))
one("(a) switch, h_max 1", sw, BS3(), 1); one("(a) switch, h_max 1, h_min 1e-12", sw, BS3(), 1; h_min = 1//10^12)
one("(b) domain edge", ODE((x,t) -> SVector(-sqrt(1 - x[1])), SVector(1.0)), BS3(), 1)
one("(c) cancelling row, DP5", ODE((x,t) -> SVector(0.0, 1e-13, 0.0, -1000(x[4] - (x[2]+x[6])/2), 0.0, 0.0), ones(SVector{6})), DP5(), 100; hor = 1.0)
one("(d) fast pole, DP5", fast, DP5(), 100; hor = 1.0)
one("(d) one inert state ahead", ODE((x,t) -> SVector(0.0, -1000(x[2]-x[3]), -x[3]), SVector(1.0, 1.0, 1.0)), DP5(), 100; hor = 1.0)
