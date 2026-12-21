# What a paced run sees of the drain's compile: the pacer's peak debt over the
# first 20 frames of a process's first run, with and without a `precompile` of
# the harness writer's thunk where a door would run it, and over a second run.
# Run from a tree's root:
#   julia --project=test --startup-file=no paced_first.jl <faces> <trace> <door>
# `faces` is even. `trace` and `door` are true or false. Every figure is in ms.

include(joinpath(pwd(), "test", "repl.jl"))
n_faces, trace_switch, at_door = parse(Int, ARGS[1]), parse(Bool, ARGS[2]), parse(Bool, ARGS[3])
n = n_faces ÷ 2
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
ms(seconds) = round(1e3seconds; digits = 3)

sim = Simulation(wide(n); Δt_frame = 1//100)
function paced_run()
    init!(sim, wide_zero(n); trace = trace_switch)
    at_door && precompile(sim.data_plane.harness_drain, ())
    run!(sim; t_end = 0.2, pace = 1)
    latest(sim).status.pacer
end
first_run = paced_run()
second_run = paced_run()
println("paced faces=$n_faces trace=$trace_switch door=$at_door: first run peak debt ",
        ms(first_run.peak_debt), ", forgiven ", ms(first_run.forgiven), ", overruns ",
        first_run.overruns, "; second run peak debt ", ms(second_run.peak_debt), ", forgiven ",
        ms(second_run.forgiven), ", overruns ", second_run.overruns)
