# p4_ir.jl: the optimized LLVM IR and the native code of every taker, written to
# review/ir/, for a read of each busy span from the take to the leave. From
# review_wt's root:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../review/p4_ir.jl
module P4
include(joinpath(pwd(), "test", "repl.jl"))
using Test, InteractiveUtils
include(joinpath(pwd(), "test", "utils.jl"))
wide_root_inputs(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                      input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n],
                                          ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, c = SVector{3,Float64}, k = Int, on = Bool)
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.c[1] + u.k * u.on,)
root() = Group((; s = Sink()); input_wires = ("a" => "s/a", "c" => "s/c", "k" => "s/k", "on" => "s/on"))
cond() = set(u = (a = 0.0, c = SVector(0.0, 0.0, 0.0), k = 0, on = false))

sim = Simulation(root(); Δt_frame = 1 // 1000)
handle = attach!(sim, Pad("p"), Enumerated("a", "c", "k", "on"))
init!(sim, cond())
four = ("a" => 0.5, "c" => SVector(1.0, 2.0, 3.0), "k" => 7, "on" => true)
stage!(handle, four...); step!(sim); stage!(handle, "a" => 1.0); step!(sim)
pending(handle, 1); stage!(handle, "a" => 1.0); pending(handle, 1); step!(sim)
wide = Simulation(wide_root_inputs(150); Δt_frame = 1 // 1000)
gui = attach!(wide, Pad("gui"), Greedy())
init!(wide, wide_zero(150))
stage!(gui, "b150" => 1.0); step!(wide)

w, ww = handle.writer, gui.writer
pos4 = Redstone._typed_positions(w.faces, w.types, four)
pos1 = Redstone._typed_positions(w.faces, w.types, ("a" => 1.0,))
out = joinpath(pwd(), "..", "review", "ir")
mkpath(out)
targets = [
    ("merge4", Redstone._merge_cell!, (Redstone.StagingCell, typeof(pos4), typeof(four))),
    ("merge1", Redstone._merge_cell!, (Redstone.StagingCell, typeof(pos1), Tuple{Pair{String,Float64}})),
    ("drain4", Redstone._drain!, (typeof(sim.model.exec.table), typeof(w), typeof(sim.run.trace), Int)),
    ("drain300", Redstone._drain!, (typeof(wide.model.exec.table), typeof(ww), typeof(wide.run.trace), Int)),
    ("copy_slot", Redstone._copy_slot!, (Redstone.StagingCell, Int, Int, Ptr{UInt8}, UInt)),
    ("discard_held300", Redstone._discard_held!, (typeof(ww), Redstone.DiagCell, Int)),
    ("discard_staged300", Redstone._discard_staged!, (typeof(ww), Redstone.DiagCell, Int)),
    ("discard_late300", Redstone._discard_late_batch!, (typeof(ww), Redstone.DiagCell, Int)),
    ("empty_cell", Redstone._empty_cell!, (Redstone.StagingCell,)),
    ("wait_busy", Redstone._wait_busy!, (Redstone.StagingCell,)),
    ("wait_pending", Redstone._wait_pending!, (Redstone.StagingCell,)),
    ("try_pending", Redstone._try_pending!, (Redstone.StagingCell,)),
    ("leave", Redstone._leave!, (Redstone.StagingCell, UInt8)),
]
for (name, f, types) in targets
    open(io -> code_llvm(io, f, types; debuginfo = :none), joinpath(out, name * ".ll"), "w")
    open(io -> code_native(io, f, types; debuginfo = :none), joinpath(out, name * ".s"), "w")
end
println("written ", length(targets), " pairs to ", out)
end
