# p3_where.jl: where a stage of 33 and of 300 pairs allocates. From review_wt's root:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../review/p3_where.jl
module P3
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
wide_root_inputs(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                      input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n],
                                          ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
wide = Simulation(wide_root_inputs(150); Δt_frame = 1 // 1000)
gui = attach!(wide, Pad("gui"), Greedy())
init!(wide, wide_zero(150))
# a literal call of 33 pairs, no splat anywhere
names33 = [String(gui.writer.faces[i]) for i in 1:33]
args = join(["\"$(names33[i])\" => $(Float64(i))" for i in 1:33], ", ")
@eval lit33(handle) = stage!(handle, $(Meta.parse("($args,)").args...))
lit33(gui); step!(wide); lit33(gui)
println("a literal call of 33 pairs: ", allocated_bytes(lit33, gui), " B")
for n in (33, 300)
    ps = Tuple(String(gui.writer.faces[i]) => Float64(i) for i in 1:n)
    w = gui.writer
    positions = Redstone._typed_positions(w.faces, w.types, ps)
    f1(w, ps) = Redstone._typed_positions(w.faces, w.types, ps)
    f2(positions) = all(>(0), positions)
    lay = Redstone._batch_layout(w.cell)
    f3(lay, positions) = Redstone._value_offsets(lay[1], lay[2], positions)
    value_ats = f3(lay, positions)
    f4(cell, positions, ps) = Redstone._merge_cell!(cell, positions, ps)
    f5(address, value_ats, ps) = Redstone._store_values!(address, value_ats, ps)
    f1(w, ps); f2(positions); f3(lay, positions); f4(w.cell, positions, ps)
    println("$n: _typed_positions ", allocated_bytes(f1, w, ps), " all ", allocated_bytes(f2, positions),
            " _value_offsets ", allocated_bytes(f3, lay, positions), " _merge_cell! ", allocated_bytes(f4, w.cell, positions, ps))
    GC.@preserve w begin
        address = Redstone._cell_address(w.cell)
        f5(address, value_ats, ps)
        println("   _store_values! ", allocated_bytes(f5, address, value_ats, ps))
    end
    Redstone._leave!(w.cell, Redstone.CELL_EMPTY)
end
end
