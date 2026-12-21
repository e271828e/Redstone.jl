# The pacer's peak debt over the first 20 frames of a process's first run with
# two devices rostered: a `Pad` claiming the `a` faces, and a `TailProbe` that
# waits on each snapshot. Run from the root of a tree with the cure and of one
# without:
#   julia --project=test --startup-file=no paced_device.jl <faces> <trace>
# `faces` is even. Every figure is in ms.

include(joinpath(pwd(), "test", "repl.jl"))
n_faces, trace_switch = parse(Int, ARGS[1]), parse(Bool, ARGS[2])
n = n_faces ÷ 2
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
ms(seconds) = round(1e3seconds; digits = 3)

sim = Simulation(wide(n); Δt_frame = 1//100)
attach!(sim, Pad("pad"), Enumerated(("a$i" for i in 1:n)...))
attach!(sim, TailProbe(), NoClaim())
function paced_run()
    init!(sim, wide_zero(n); trace = trace_switch)
    run!(sim; t_end = 0.2, pace = 1)
    latest(sim).status.pacer
end
first_run = paced_run()
second_run = paced_run()
println("paced with devices, ", basename(pwd()), " faces=$n_faces trace=$trace_switch: first run peak debt ",
        ms(first_run.peak_debt), ", forgiven ", ms(first_run.forgiven), ", overruns ",
        first_run.overruns, "; second run peak debt ", ms(second_run.peak_debt), ", overruns ",
        second_run.overruns)
