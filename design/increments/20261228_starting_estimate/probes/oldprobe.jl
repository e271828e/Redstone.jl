include("bound_defs.jl")
# the older notes' rule: the probe up to the longest step allowed, blind to `t_end`
function older(c)
    r = nrm(c.f0, c.sc); h0 = min(0.01/r, c.bound); f1 = euler(c, h0)
    m = max(nrm(c.f0, c.tolsc), nrm(f1 .- c.f0, c.tolsc)/h0); (min(100h0, (0.01/m)^(1/c.p)), 2)
end
data(t) = t ≤ 1.0 ? sin(3t) : error("past the end of the data")
recorded = ODE((x,t) -> SVector((data(t) - x[1])/0.3), SVector(0.0))
for hm in (1, 100), A in (BS3, DP5)
    old = try m = Model(recorded; h_max = hm, algorithm = A()); init!(m); h, _ = older(ctx(m, A(), Float64(hm))); "estimate $h" catch e; "throws: " * sprint(showerror, e) end
    new = try m = Model(recorded; h_max = hm, algorithm = A()); init!(m); while m.exec.clock.t < 1 - 1e-12; step!(m; land_at = 1.0); end; "runs to 1 s, first estimate $(EST[])" catch e; "throws" end
    println("$A h_max $hm, data and run end at 1 s | older probe: $old | probe within h_min: $new")
end
# a quiet stretch, then a load that empties the state: does a bound on the first step save it?
for A in (BS3, DP5), b in (Inf, 1e-1, 1e-3), h_max in (100, 1)
    BOUND[] = b
    c = ODE((x,t) -> SVector((t > 30 ? 0.0 : 1.0) - sqrt(x[1])), SVector(1.0))
    r = try m = Model(c; h_max, algorithm = A()); init!(m); while m.exec.clock.t < 40 - 1e-9; step!(m; land_at = 40.0); end; "runs" catch e; "throws at t = $(round(e.t_entry; digits=3))" end
    println("tank at rest, inflow stops at 30 s, $A h_max $h_max h_max_start $b: $r")
end
