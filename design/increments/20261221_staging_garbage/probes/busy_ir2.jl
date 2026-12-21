# busy_ir2.jl: the machine code of the door's `_empty_cell!` and the three
# discard functions, for a scan from the take to the leave. From wt's root:
#   julia --project=test --startup-file=no ../probes/busy_ir2.jl
include(joinpath(pwd(), "..", "probes", "smoke.jl"))
using InteractiveUtils
w = handle.writer
out = joinpath(pwd(), "..", "probes")
for (name, f, types) in (("empty_cell", Redstone._empty_cell!, (Redstone.StagingCell,)),
                         ("discard_staged", Redstone._discard_staged!, (typeof(w), Redstone.DiagCell, Int)),
                         ("discard_late_batch", Redstone._discard_late_batch!, (typeof(w), Redstone.DiagCell, Int)),
                         ("discard_held", Redstone._discard_held!, (typeof(w), Redstone.DiagCell, Int)),
                         ("wait_pending", Redstone._wait_pending!, (Redstone.StagingCell,)))
    open(io -> code_llvm(io, f, types; debuginfo = :none), joinpath(out, "ir_$name.ll"), "w")
end
