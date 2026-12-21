# busy_ir3.jl: the machine code of `_copy_slot!` and `_merge_cell!` on the revised
# tree, for a scan from the take to the leave. From wt's root:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../probes/busy_ir3.jl
include(joinpath(pwd(), "..", "probes", "smoke.jl"))
using InteractiveUtils
w = handle.writer
pos = Redstone._typed_positions(w.faces, w.types, ("a" => 1.0,))
out = joinpath(pwd(), "..", "probes")
open(io -> code_llvm(io, Redstone._copy_slot!, (Redstone.StagingCell, Int, Int, Ptr{UInt8}, UInt); debuginfo = :none),
     joinpath(out, "ir_copy_slot.ll"), "w")
open(io -> code_llvm(io, Redstone._merge_cell!, (Redstone.StagingCell, typeof(pos), Tuple{Pair{String,Float64}}); debuginfo = :none),
     joinpath(out, "ir_merge_cell2.ll"), "w")
