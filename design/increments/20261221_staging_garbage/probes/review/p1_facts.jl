# p1_facts.jl: layout facts, allocation edge cases and a convert that breaks its
# contract. From review_wt's root:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../review/p1_facts.jl
module P1
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))

wide_root_inputs(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                      input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n],
                                          ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))

struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64}, k = Int, on = Bool)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1] + u.k * u.on,)
root() = Group((; s = Sink()); input_wires = ("a" => "s/a", "b" => "s/b", "c" => "s/c", "k" => "s/k", "on" => "s/on"))
cond() = set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0), k = 0, on = false))

sim = Simulation(root(); Δt_frame = 1 // 1000)
handle = attach!(sim, Pad("p"), Enumerated("a", "b", "c", "k", "on"))
init!(sim, cond())
w = handle.writer
C = typeof(w.cell)
B = fieldtype(C, 2)
println("cell type ", C)
println("isbitstype(B) ", isbitstype(B), "  allocatedinline ", Base.allocatedinline(B))
println("fieldoffset state ", fieldoffset(C, 1), " batch ", fieldoffset(C, 2),
        "  batch: staged ", fieldoffset(B, 1), " mask ", fieldoffset(B, 2), " sizeof ", sizeof(B))
println("_batch_layout ", Redstone._batch_layout(w.cell))
V = fieldtype(B, 1)
println("value offsets ", [fieldoffset(V, i) for i in 1:fieldcount(V)])
# cross-check: what the raw word reads against @atomic
stage!(handle, "a" => 1.5)
println("word via @atomic ", @atomic(w.cell.state), " via pointer ",
        GC.@preserve w unsafe_load(Redstone._cell_address(w.cell)))
println("batch via field ", w.cell.batch, "\n   via _held_batch ", Redstone._held_batch(w.cell))
step!(sim)

# allocation edge cases
dup = ("a" => 1.0, "a" => 2.0)
stage!(handle, dup...); step!(sim)
println("duplicate face: ", allocated_bytes(stage!, handle, dup...), " B")
step!(sim); println("  newest wins: ", signal(sim, "", :a))
syms = (:a => 1.0, :b => 2.0, :c => SVector(1.0, 2.0, 3.0), :k => 3, :on => true)
stage!(handle, syms...); step!(sim)
println("five Symbol keys: ", allocated_bytes(stage!, handle, syms...), " B")
step!(sim)
none = ()
println("no pair: ", allocated_bytes(stage!, handle), " B")
sub = (SubString("ab", 1, 1) => 1.0,)
stage!(handle, sub...)
println("SubString key: ", allocated_bytes(stage!, handle, sub...), " B")
step!(sim)

wide = Simulation(wide_root_inputs(150); Δt_frame = 1 // 1000)
gui = attach!(wide, Pad("gui"), Greedy())
init!(wide, wide_zero(150))
for n in (16, 32, 33, 40, 64, 300)
    ps = Tuple(String(gui.writer.faces[i]) => Float64(i) for i in 1:n)
    stage!(gui, ps...); step!(wide)
    stage!(gui, ps...); step!(wide)
    b = allocated_bytes(stage!, gui, ps...)
    t = @elapsed for _ in 1:1000; stage!(gui, ps...); end
    step!(wide)
    ok = all(signal(wide, "", gui.writer.faces[i]) === Float64(i) for i in 1:n)
    println("wide writer, $n pairs: ", b, " B, ", round(t * 1e6 / 1000, digits = 2), " µs a call, applied ", ok)
end
# the harness writer, four faces, under the roster lock
hs = ("a" => 1.0, "b" => 2.0)
plain = Simulation(root(); Δt_frame = 1 // 1000); init!(plain, cond())
stage!(plain, hs...); step!(plain)
println("stage!(sim, two pairs): ", allocated_bytes(stage!, plain, hs...), " B")

# pending at a bad slot, the cell empty
step!(sim)
println("pending(handle, 99) on an empty cell: ",
        try; pending(handle, 99); catch err; typeof(err); end)

# a convert that breaks its contract: Float64 from a Narrow returns a Float32,
# and from a Wide returns three Float64.
struct Narrow; x::Float64; end
struct Wide; x::Float64; end
Base.convert(::Type{Float64}, n::Narrow) = Float32(n.x)
Base.convert(::Type{Float64}, w::Wide) = (w.x, w.x, w.x)
stage!(handle, "b" => 7.0); step!(sim)
stage!(handle, "a" => Narrow(0.1))
println("a Narrow staged to a: pending ", pending(handle, 1), " diag ring ",
        length((@atomic handle.diag_cell.batch).ring))
step!(sim); println("  applied a = ", signal(sim, "", :a))
stage!(handle, "a" => Wide(5.0))
println("a Wide staged to a: pending a ", pending(handle, 1), " b ", pending(handle, 2),
        " c ", pending(handle, 3))
println("  raw batch ", staged_batch(w))
step!(sim); println("  applied a = ", signal(sim, "", :a), " b = ", signal(sim, "", :b), " c = ", signal(sim, "", :c))
end
