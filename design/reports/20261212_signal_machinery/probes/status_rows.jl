# Which of the status record's fields keep it out of a bits-type row? Baseline tree.
using Redstone
const R = Redstone
struct RowAsBuilt            # prototype B's WriterRow
    totals::R.KindCounts
    heartbeat::Float64       # NaN for none
    task_state::UInt8        # index into TASK_STATES, 0 for none
end
struct RowUnionHeartbeat     # the published field types where they are already bits
    totals::R.KindCounts
    heartbeat::Union{Nothing,Float64}
    task_state::UInt8
end
struct RowSymbolState
    totals::R.KindCounts
    heartbeat::Union{Nothing,Float64}
    task_state::Union{Nothing,Symbol}
end
for T in (R.WriterStatus, R.PacerStatus, R.KindCounts, RowAsBuilt, RowUnionHeartbeat, RowSymbolState)
    println(rpad(nameof(T), 20), " isbitstype ", rpad(isbitstype(T), 6), " sizeof ", sizeof(T),
            "  array stores inline, pointer-free: ", Base.allocatedinline(T) && Base.datatype_pointerfree(T))
end
const m = Matrix{RowUnionHeartbeat}(undef, 3, 4)
m[2, 3] = RowUnionHeartbeat(R.KindCounts(), nothing, 0x01)
m[1, 3] = RowUnionHeartbeat(R.KindCounts(), 2.5, 0x02)
println("round trip: ", m[2, 3].heartbeat === nothing, " ", m[1, 3].heartbeat === 2.5)
fill_rows!(m, c) = (for i in axes(m, 1); m[i, c] = RowUnionHeartbeat(R.KindCounts(), isodd(i) ? nothing : 1.0, 0x01); end; nothing)
fill_rows!(m, 1)
println("store allocates ", @allocated(fill_rows!(m, 2)), " B")
