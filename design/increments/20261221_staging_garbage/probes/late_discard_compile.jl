# late_discard_compile.jl: what a replaying advance's tail compiles once per
# writer type, after the replay door: `_discard_late_batch!`. From wt's root:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../probes/late_discard_compile.jl
include(joinpath(pwd(), "test", "repl.jl"))
wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
sim = Simulation(wide(8); Δt_frame = 1//10)
handle = attach!(sim, Pad("a"), Enumerated(("a$i" for i in 1:5)...))
init!(sim, wide_zero(8))
stage!(handle, "a1" => 1.0); step!(sim; frames = 2)
ms(s) = round(1e3s; digits = 2)
for (label, w) in (("device writer", handle.writer), ("harness writer", sim.data_plane.harness))
    precompile(Redstone._discard_staged!, (typeof(w), Redstone.DiagCell, Int))   # as the replay door does
    t = @elapsed precompile(Redstone._discard_late_batch!, (typeof(w), Redstone.DiagCell, Int))
    println(label, ": the late discard's compile ", ms(t), " ms")
end
