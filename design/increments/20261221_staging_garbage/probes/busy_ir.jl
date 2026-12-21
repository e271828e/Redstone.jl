# busy_ir.jl: the calls between each taker's take and leave, read off the
# optimized LLVM IR. Run from the worktree's root.
include(joinpath(pwd(), "..", "probes", "smoke.jl"))
using InteractiveUtils
w = handle.writer
pos = Redstone._typed_positions(w.faces, w.types, four)
function span(f, types; label)
    ir = split(sprint(io -> code_llvm(io, f, types; debuginfo = :none)), "\n")
    take = findfirst(l -> occursin("cmpxchg", l), ir)
    leave = findlast(l -> occursin("store atomic", l) && occursin("release", l), ir)
    calls = unique([strip(replace(l, r"%[\w.\"]+ = " => "")) for l in ir[something(take, 1):something(leave, length(ir))]
                    if occursin(r"\bcall\b|invoke", l)])
    println(label, ": take at ", take, ", leave at ", leave)
    foreach(c -> println("    ", first(c, 140)), calls)
    loads = findall(l -> occursin(r"memcpy|load <|load \[|load double", l), ir)
    println("    loads/memcpy at ", loads)
end
span(Redstone._merge_cell!, (Redstone.StagingCell, typeof(pos), typeof(four)); label = "_merge_cell!")
span(Redstone._drain!, (typeof(sim.model.exec.table), typeof(w), Nothing, Int); label = "_drain!")
span(Redstone._pending_slot, (Redstone.Writer, Int); label = "_pending_slot")
span(Redstone._wait_busy!, (Redstone.StagingCell,); label = "_wait_busy!")
