include("bound_defs.jl")
# reach in the first step, then the largest over the whole run
function one(tag, c, alg, hm, hor)
    for b in (Inf, 1e-1, 1e-2, 1e-3)
        BOUND[] = b
        s = try
            m = Model(c; h_max = hm, algorithm = alg); init!(m); P.n = 0; P.reach = 0.0; P.on = true
            step!(m); r1 = P.reach; n1 = P.n; h1 = m.exec.clock.t; lens = [h1]
            while m.exec.clock.t < hor - 1e-9; t = m.exec.clock.t; step!(m; land_at = hor); push!(lens, m.exec.clock.t - t); end
            @sprintf "first %8.2g evals %2d reach %8.2g | run: reach %8.2g steps %4d evals %5d  lengths %s" h1 n1 r1 P.reach m.steps P.n join([@sprintf("%.2g", l) for l in lens[1:min(end,7)]], " ")
        catch e; "THROWS " * string(nameof(typeof(e isa StepError ? e.cause : e))); end
        P.on = false
        @printf "%-26s bound %-5g %s\n" tag b s
    end
end
for A in (BS3, DP5)
    one("T5 rest+fast pole $A", rest, A(), 100, 10.0)
    one("drift to a pole -10 $A", ODE((x,t) -> SVector(-10(x[1]-x[2]), 1e-13), SVector(1.0, 1.0)), A(), 100, 50.0)
    one("rest, source from t=2 $A", ODE((x,t) -> SVector(max(t - 2, 0.0) - x[1]), SVector(0.0)), A(), 100, 50.0)
    # at rest under a load that starts at 2 s, on a state with an edge at 1.2: an over-long attempt throws
    one("rest, load, domain $A", ODE((x,t) -> SVector(0.1*(t > 2) - 0.2*(1 - sqrt(1.2 - x[1]) + sqrt(1.2) - 1)), SVector(0.0)), A(), 100, 50.0)
end
