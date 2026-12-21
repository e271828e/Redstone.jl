# The first frame that applies a batch from a writer, in a fresh process, with
# and without a `precompile` of its thunk where a door would run it.
# Run from a tree's root:
#   julia --project=test --startup-file=no first_drain.jl live|replay <faces> <trace> <door>
# `faces` is even. `trace` and `door` are true or false. Every figure is in ms.

include(joinpath(pwd(), "test", "repl.jl"))
input_mode, n_faces = ARGS[1], parse(Int, ARGS[2])
trace_switch, at_door = parse(Bool, ARGS[3]), parse(Bool, ARGS[4])
n = n_faces ÷ 2
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
ms(seconds) = round(1e3seconds; digits = 3)

sim = Simulation(wide(n); Δt_frame = 1//1000)
t_door, t_door_again, reached = 0.0, 0.0, true
if input_mode == "live"
    init!(sim, wide_zero(n); trace = trace_switch)
    at_door && (t_door = @elapsed reached = precompile(sim.data_plane.harness_drain, ()))
    t_quiet = @elapsed step!(sim)                # the loop's own compile, no batch staged
    t_quiet_second = @elapsed step!(sim)
    t_stage = @elapsed stage!(sim, "b$n" => 1.0)
    t_first = @elapsed step!(sim)                # the first frame that drains a batch
    stage!(sim, "a$n" => 1.0)
    t_second = @elapsed step!(sim)
    if at_door                                   # a later door finds the thunk's type compiled
        init!(sim, wide_zero(n); trace = trace_switch)
        t_door_again = @elapsed precompile(sim.data_plane.harness_drain, ())
    end
else
    # A hand-built recording, so no live drain compiles the scatter first.
    init!(sim, wide_zero(n))
    opened = trace(sim)
    recording = Redstone.Trace(opened.header, opened.schemas,
                               [Redstone.TraceBatch(3, 1, Pair{Int,Any}[n_faces => 1.0]),
                                Redstone.TraceBatch(4, 1, Pair{Int,Any}[n => 1.0])], 5)
    t_stage = @elapsed replay!(sim, recording; to_boundary = 1, trace = trace_switch)
    if at_door
        thunk = sim.run.feed.records[1].thunk
        t_door = @elapsed reached = precompile(thunk, (typeof(sim.run.trace),))
        t_door_again = @elapsed precompile(sim.run.feed.records[2].thunk, (typeof(sim.run.trace),))
    end
    t_quiet, t_quiet_second = @elapsed(step!(sim)), 0.0    # `step!`'s own compile, no record due
    t_first = @elapsed step!(sim)                # the first frame that applies a record
    t_second = @elapsed step!(sim)
end
println("$input_mode faces=$n_faces trace=$trace_switch door=$at_door: precompile ", ms(t_door),
        " (returned $reached, again ", ms(t_door_again), "), quiet first ", ms(t_quiet),
        ", quiet second ", ms(t_quiet_second), ", stage or replay! ", ms(t_stage),
        ", first applying ", ms(t_first), ", second applying ", ms(t_second))
