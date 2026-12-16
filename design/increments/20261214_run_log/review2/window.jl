include("defs.jl")
using InteractiveUtils
# no safepoint or call between the load of the count and the store of the mark?
code_llvm(stdout, Redstone._collect_dropped_logs, (Int,); debuginfo = :none, optimize = true)
