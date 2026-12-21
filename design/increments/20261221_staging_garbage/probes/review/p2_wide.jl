# p2_wide.jl: a stage of many pairs, measured through a wrapper that takes the
# tuple, so the measurement's own splat is not counted. From review_wt's root:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../review/p2_wide.jl
module P2
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
wide_root_inputs(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                      input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n],
                                          ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))

stage_tuple(handle, ps) = stage!(handle, ps...)
inner(handle, ps) = Redstone.stage_writes!(handle.writer, ps, handle.claimedby, handle.diag_cell, handle.who, nothing)
function timed(f, handle, ps, n)
    t0 = time_ns()
    for _ in 1:n; f(handle, ps); end
    (time_ns() - t0) / n
end

wide = Simulation(wide_root_inputs(150); Δt_frame = 1 // 1000)
gui = attach!(wide, Pad("gui"), Greedy())
init!(wide, wide_zero(150))
for n in (16, 31, 32, 33, 40, 64, 300)
    ps = Tuple(String(gui.writer.faces[i]) => Float64(i) for i in 1:n)
    stage_tuple(gui, ps); step!(wide); stage_tuple(gui, ps); inner(gui, ps); step!(wide)
    outer_b = allocated_bytes(stage_tuple, gui, ps)
    inner_b = allocated_bytes(inner, gui, ps)
    ns = timed(stage_tuple, gui, ps, 10_000)
    step!(wide)
    ok = all(signal(wide, "", gui.writer.faces[i]) === Float64(i) for i in 1:n)
    println("$n pairs: stage! ", outer_b, " B, the shim ", inner_b, " B, ", round(ns, digits = 1), " ns a call, applied ", ok)
end
# where the 32-pair call allocates
ps = Tuple(String(gui.writer.faces[i]) => Float64(i) for i in 1:32)
positions = Redstone._typed_positions(gui.writer.faces, gui.writer.types, ps)
println("positions type ", typeof(positions))
f1(w, ps) = Redstone._typed_positions(w.faces, w.types, ps)
f1(gui.writer, ps); println("_typed_positions: ", allocated_bytes(f1, gui.writer, ps), " B")
f2(positions) = all(>(0), positions)
f2(positions); println("all: ", allocated_bytes(f2, positions), " B")
lay = Redstone._batch_layout(gui.writer.cell)
f3(lay, positions) = Redstone._value_offsets(lay[1], lay[2], positions)
f3(lay, positions); println("_value_offsets: ", allocated_bytes(f3, lay, positions), " B")
f4(cell, positions, ps) = Redstone._merge_cell!(cell, positions, ps)
f4(gui.writer.cell, positions, ps); println("_merge_cell!: ", allocated_bytes(f4, gui.writer.cell, positions, ps), " B")
end
