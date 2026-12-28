# The three constants of `start!`, varied one at a time over the toy models: the evaluations
# over whole runs, the rejections of first steps and the longest reach of a first step.
include("est.jl")
const VALUES = (Ref(0.01), Ref(0.01), Ref(1.0))     # the probe's, the error's, the cap's
source = read(joinpath(pkgdir(Redstone), "src", "stepper.jl"), String)
code = source[first(findfirst("function start!(stepper::RKStepper", source)):end]
code = code[1:last(findfirst("\nend\n", code))]
for (old, new) in ("STEP_START_PROBE /" => "\$(VALUES[1])[] /", "STEP_START_ERROR /" => "\$(VALUES[2])[] /", "min(1 / rate" => "min(\$(VALUES[3])[] / rate")
    @assert occursin(old, code); global code = replace(code, old => new)
end
Redstone.eval(eval(Meta.parse("quote $code end")))
function total(alg, bound)
    n = rejected = thrown = 0; reach = 0.0
    for (_, f, x0, horizon) in PROBLEMS
        m = Model(Group((; c = ODE(f, x0))); h_max = bound, algorithm = alg); init!(m)
        P.n = 0; P.reach = 0.0; P.on = true
        try
            step!(m; land_at = horizon); rejected += (P.n - 2) ÷ (alg isa BS3 ? 4 : 7) - 1
            reach = max(reach, P.reach / max(maximum(abs, x0), 1))
            while m.exec.clock.t < horizon - 1e-9; step!(m; land_at = horizon); end
        catch; thrown += 1 end
        P.on = false; n += P.n
    end
    @sprintf "%6d /%2d /%8.2g /%d" n rejected reach thrown
end
algs = (BS3(), DP5(), BS3(reltol = 1e-6, abstol = 1e-9), DP5(reltol = 1e-7, abstol = 1e-9))
println(" "^32, "evaluations / first rejections / relative reach / throws, h_max 100: BS3 1e-3 | DP5 1e-3 | BS3 1e-6 | DP5 1e-7")
for values in ((0.01, 0.01, 1.0), (0.001, 0.01, 1.0), (0.1, 0.01, 1.0), (0.01, 0.001, 1.0), (0.01, 0.1, 1.0), (0.01, 1.0, 1.0),
               (0.01, 0.01, 0.1), (0.01, 0.01, 10.0), (0.01, 0.01, Inf))
    foreach((r, v) -> r[] = v, VALUES, values)
    @printf "probe %-5g error %-5g cap %-4g  %s\n" values... join((total(alg, 100//1) for alg in algs), " | ")
end
