using Redstone
const R = Redstone
for K in R.KINDS
    println(rpad(nameof(K), 24), " isbits=", isbitstype(K), "  ",
            join(["$(n)::$(t)" for (n, t) in zip(fieldnames(K), fieldtypes(K))], ", "))
end
println("KindCounts: ", sizeof(R.KindCounts), " B isbits=", isbitstype(R.KindCounts))
println("PacerStatus: ", sizeof(R.PacerStatus), " B isbits=", isbitstype(R.PacerStatus))
struct Row; totals::R.KindCounts; suppressed::R.KindCounts; heartbeat::Float64; task_state::UInt8; end
println("writer row with suppressed: ", sizeof(Row), " B isbits=", isbitstype(Row))
using Mmap
m = Mmap.mmap(Matrix{Row}, (3, 1000)); println("mmap of rows ok: ", size(m), "  zero row heartbeat = ", repr(m[1].heartbeat))
struct U; h::Union{Nothing,Float64}; end; println("Union field: isbitstype=", isbitstype(U), " pointer-free=", Base.datatype_pointerfree(U))
