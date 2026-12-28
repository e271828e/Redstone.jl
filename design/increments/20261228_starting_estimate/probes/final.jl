include("est.jl")
mk(f, x0, alg, bound) = (m = Model(Group((; c = ODE(f, x0))); h_max = bound, algorithm = alg); init!(m); m)
algs = (("BS3 1e-3", BS3()), ("DP5 1e-7", DP5(reltol=1e-7, abstol=1e-9)))
extra = [("rest, driven t^2", (x,t) -> SVector((t^2 - x[1])/0.3), SVector(0.0), 10.0),
         ("aliased sin^2(4pi t)", (x,t) -> SVector(sinpi(4t)^2), SVector(0.0), 10.0)]
for (an, alg) in algs, bound in (1//50, 1//1, 10//1, 1000//1)
    println("## $an h_max=$(Float64(bound))")
    for (name, f, x0, hor) in [PROBLEMS; extra]
        m = mk(f, x0, alg, bound); P.n = 0; P.reach = 0.0; P.on = true
        r = try
            step!(m; land_at = hor); h1 = m.exec.clock.t; n1 = P.n; reach = P.reach; fl = m.floor_step > 0
            while m.exec.clock.t < hor - 1e-12; step!(m; land_at = hor); end
            @sprintf "%8.1e %3d %6.0e %5d %6d  %s x1(T)=%.5g" h1 n1 reach m.steps P.n (fl ? "FLOOR" : "") m.exec.xbuf[1]
        catch e; "THROWS " * string(nameof(typeof(e.cause))); end
        P.on = false
        @printf "%-22s %s\n" name r
    end
end
drive = (x,t) -> SVector((sin(3t) - x[1])/0.3)
for (an, alg) in algs, f in (drive, kep), bound in (10//1, 1000//1)
    function ends(cut)
        m = mk(f, f === kep ? SVector(0.2,0.0,0.0,3.0) : SVector(0.0), alg, bound); c = Float64[]
        while m.exec.clock.t < min(cut, 6.0) && length(c) < 300; step!(m; land_at = cut); push!(c, m.exec.clock.t); end; c
    end
    whole = ends(Inf)
    ok = all([1e-6, 1e-5, 1e-4, 1e-3, 1e-2, 0.05, 0.5, 5.0]) do cut
        c = ends(cut); n = length(c) - 1; c[1:n] == whole[1:n]
    end
    println("$an ", f === kep ? "Kepler" : "driven", " h_max=$(Float64(bound)): every cut run is a prefix of the whole one: ", ok)
end
