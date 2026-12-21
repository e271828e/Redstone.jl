include(joinpath(pwd(), "..", "probes", "smoke.jl"))
using InteractiveUtils
w = handle.writer
pos = Redstone._typed_positions(w.faces, w.types, four)
out = joinpath(pwd(), "..", "probes")
open(io -> code_llvm(io, Redstone._merge_cell!, (Redstone.StagingCell, typeof(pos), typeof(four)); debuginfo = :none), joinpath(out, "ir_merge_cell.ll"), "w")
open(io -> code_llvm(io, Redstone._pending_slot, (Redstone.Writer, Int); debuginfo = :none), joinpath(out, "ir_pending_slot.ll"), "w")
open(io -> code_llvm(io, Redstone._drain!, (typeof(sim.model.exec.table), typeof(w), Nothing, Int); debuginfo = :none), joinpath(out, "ir_drain.ll"), "w")
