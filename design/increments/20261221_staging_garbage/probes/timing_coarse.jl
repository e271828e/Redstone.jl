# timing_coarse.jl: the time of a stage and of a drain at 4 and at 300 faces, one
# task, coarse: the least of 20 means of 2000 calls, in ns. Run from the tree's root:
#   julia --project=test --startup-file=no ../probes/timing_coarse.jl
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, d = Float64)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.d,)
sink_root() = Group((; sink = Sink()); input_wires = ("a" => "sink/a", "b" => "sink/b", "c" => "sink/c", "d" => "sink/d"))
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
function ns(f::F, args...; n = 2000) where {F}
    for _ in 1:n; f(args...); end
    best = Inf
    for _ in 1:20
        t0 = time_ns(); for _ in 1:n; f(args...); end
        best = min(best, (time_ns() - t0) / n)
    end
    round(best; digits = 1)
end
stage_only(h, w, pairs) = (stage!(h, pairs...); Redstone._wait_pending!(w.cell) && Redstone._leave!(w.cell, Redstone.CELL_EMPTY); nothing)
emptied(w) = (Redstone._wait_pending!(w.cell) && Redstone._leave!(w.cell, Redstone.CELL_EMPTY); nothing)
stage_drain(sim, h, pairs) = (stage!(h, pairs...); drain!(sim, sim.data_plane.roster); nothing)
for trace_switch in (true, false)
    println("trace = ", trace_switch)
    sim = Simulation(sink_root(); Δt_frame = 1 // 1000)
    h = attach!(sim, Pad("p"), Enumerated("a", "b", "c", "d"))
    init!(sim, set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0)); trace = trace_switch)
    one, four = ("a" => 0.5,), ("a" => 0.5, "b" => 1.0, "c" => SVector(0.5, 0.5, 0.5), "d" => -0.5)
    e = ns(emptied, h.writer)
    println("  4 faces: stage one pair ", ns(stage_only, h, h.writer, one) - e, ", four pairs ", ns(stage_only, h, h.writer, four) - e,
            ", four merging ", ns(stage!, h, four...), "; an empty drain! ", ns(drain!, sim, sim.data_plane.roster))
    s4 = ns(stage_only, h, h.writer, four) - e
    println("           drain! of four pending ", ns(stage_drain, sim, h, four) - s4, ", of one ", ns(stage_drain, sim, h, one) - (ns(stage_only, h, h.writer, one) - e))
    sim = Simulation(wide(150); Δt_frame = 1 // 1000)
    h = attach!(sim, Pad("gui"), Greedy())
    init!(sim, wide_zero(150); trace = trace_switch)
    all300 = Tuple("$p$i" => 1.0 for p in ("a", "b") for i in 1:150)
    last1 = ("b150" => 1.0,)
    e = ns(emptied, h.writer)
    s1 = ns(stage_only, h, h.writer, last1) - e
    s300 = ns(stage_only, h, h.writer, all300; n = 200) - e
    println("  300 faces: stage one pair (the last face) ", s1, ", all 300 pairs ", s300, "; an empty drain! ", ns(drain!, sim, sim.data_plane.roster))
    println("           drain! of one pending ", ns(stage_drain, sim, h, last1) - s1, ", of 300 ", ns(stage_drain, sim, h, all300; n = 200) - s300)
end
# the slow path: a value that converts
sim = Simulation(sink_root(); Δt_frame = 1 // 1000)
h = attach!(sim, Pad("p"), Enumerated("a", "b", "c", "d"))
init!(sim, set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), d = 0.0)))
e = ns(emptied, h.writer)
println("  4 faces: stage one Int to a Float64 face ", ns(stage_only, h, h.writer, ("a" => 1,)) - e,
        ", one Float64 ", ns(stage_only, h, h.writer, ("a" => 1.0,)) - e)
