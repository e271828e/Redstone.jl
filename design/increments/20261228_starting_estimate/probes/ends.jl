include("est.jl"); import Redstone: Simulation, run!, series, reads
lag() = Group((; c = ODE((x,t) -> SVector(1 - x[1]), SVector(0.0))))
function ends(alg, stops)
    sim = Simulation(lag(); h_max = 1//10, algorithm = alg)
    stops === nothing ? init!(sim) : init!(sim; land_at = stops)
    run!(sim; t_end = 1.0); series(sim, reads()).t
end
println(pkgdir(Redstone))
for (n, a) in (("RK4", Redstone.RK4()), ("BS3", BS3()), ("DP5", DP5())), (s, l) in (("none", nothing), ("0.1 only", (0.1,)), ("0:0.1:1", 0:0.1:1))
    println(rpad("$n land_at $s", 24), join(round.(ends(a, l); digits = 4), "  "))
end
