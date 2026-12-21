include(joinpath(pwd(), "..", "probes", "smoke.jl"))
using Profile
w = handle.writer
pos = Redstone._typed_positions(w.faces, w.types, four)
run10(c, p, f) = for _ in 1:10; Redstone._merge_cell!(c, p, f); end
run10(w.cell, pos, four)
Profile.Allocs.clear()
Profile.Allocs.@profile sample_rate = 1 run10(w.cell, pos, four)
for a in Profile.Allocs.fetch().allocs[1:min(end, 4)]
    println(a.type, " ", a.size, " B")
    for fr in a.stacktrace[1:min(end, 14)]
        println("    ", fr.func, " ", basename(string(fr.file)), ":", fr.line)
    end
end
cellf(c) = (Base.donotdelete(fieldcount(fieldtype(typeof(c), 2))); nothing)
cellf(w.cell); println("fieldcount: ", @allocated cellf(w.cell))
