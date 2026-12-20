# The first frame that drains one face of a writer of 300 faces, in a fresh
# process, with the trace on or off: the difference is the write's compile.
# Run from a tree's root: julia --project=test --startup-file=no compile300.jl true|false

include(joinpath(pwd(), "test", "repl.jl"))
trace_switch = parse(Bool, ARGS[1])
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
sim = Simulation(wide(150); Δt_frame = 1//1000)
init!(sim, wide_zero(150); trace = trace_switch)
stage!(sim, "b77" => 1.0)                    # the first frame compiles the drain, its write included
t_first = @elapsed step!(sim)
stage!(sim, "b78" => 1.0)
t_second = @elapsed step!(sim)
t_trace = trace_switch ? @elapsed(trace(sim)) : 0.0
println("trace = $trace_switch: first draining step! ", round(1e3t_first; digits = 1), " ms, second ",
        round(1e3t_second; digits = 3), " ms, first trace(sim) ", round(1e3t_trace; digits = 1), " ms")
