# The estimate against `h_min`, from 1e-6 s down to 1e-17: where the probe moves no state.
include("est.jl")
models = [("spring 1e4 about 1000, x/k 1000 s", (x,t) -> SVector(x[2], -1e4(x[1]-1000.0)), SVector(1000.0, 1.0)),
          ("spring 1e4 about 1, x/k 1 s", (x,t) -> SVector(x[2], -1e4(x[1]-1.0)), SVector(1.0, 1.0)),
          ("Kepler, x/k 0.07 s", kep, SVector(0.2,0.0,0.0,3.0)), ("rest, driven sin 3t", (x,t) -> SVector((sin(3t) - x[1])/0.3), SVector(0.0))]
for alg in (BS3(), DP5()), (name, f, x0) in models, t0 in (0, 100)
    print(rpad("$(nameof(typeof(alg))) $name from $t0", 48))
    for k in (6, 9, 10, 11, 12, 13, 14, 15, 16, 17)
        m = Model(Group((; c = ODE(f, x0))); h_max = 10, h_min = 1//10^k, algorithm = alg); init!(m; t0)
        Redstone._start_stepper!(m, Inf, Inf); print(@sprintf(" %.2g", propose(m.stepper)))
    end
    println()
end
