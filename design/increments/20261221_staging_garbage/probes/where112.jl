include(joinpath(pwd(), "..", "probes", "smoke.jl"))
using Profile
w = handle.writer
println("_typed_positions: ", allocated_bytes(Redstone._typed_positions, w.faces, w.types, four))
pos = Redstone._typed_positions(w.faces, w.types, four)
println("_merge_cell!: ", allocated_bytes(Redstone._merge_cell!, w.cell, pos, four))
println("_batch_layout: ", allocated_bytes(Redstone._batch_layout, w.cell))
println("stage_writes!: ", allocated_bytes(Redstone.stage_writes!, w, four, handle.claimedby, handle.diag_cell, handle.who, nothing))
Profile.Allocs.clear()
Profile.Allocs.@profile sample_rate = 1 for _ in 1:10; stage!(handle, four...); end
for a in Profile.Allocs.fetch().allocs[1:min(end, 6)]
    println(a.type, " ", a.size, " B")
    for fr in a.stacktrace[1:min(end, 12)]
        occursin("Redstone", string(fr.file)) || occursin("where112", string(fr.file)) || continue
        println("    ", fr.func, " ", basename(string(fr.file)), ":", fr.line)
    end
end
