# A collection's pause against two things varied apart: a live plain array's size, and the garbage made since the last one.
using Printf, Statistics
const KEEP = Ref{Any}(nothing); const SINK = Ref{Any}(nothing)
@noinline function garbage(bytes, each)
    for _ in 1:(bytes ÷ (each + 16)); SINK[] = Vector{UInt8}(undef, each); end
    SINK[] = nothing
end
function pause(gb, mb, each; written = false, full = false)
    KEEP[] = nothing; GC.gc(); GC.gc()
    n = round(Int, gb * 2^30 / 8)
    KEEP[] = n == 0 ? nothing : Vector{Float64}(undef, n)
    written && fill!(KEEP[], 1.0)
    GC.gc(); GC.gc()
    ts = Float64[]
    for _ in 1:9
        GC.enable(false); garbage(mb * 2^20, each); GC.enable(true)
        g0 = Base.gc_num(); GC.gc(full); d = Base.GC_Diff(Base.gc_num(), g0)
        push!(ts, d.total_time / 1e6 / max(1, d.pause))
    end
    median(ts)
end
pause(0, 10, 960); pause(0, 10, 100_000)
for (name, each) in (("1 kB objects", 960), ("80 kB arrays", 80_000))
    println(name, ", young collection, ms.  columns: garbage MB 0 10 50 200 800")
    for gb in (0, 0.05, 5.4, 12)
        @printf("  array %5.2f GB:", gb); for mb in (0, 10, 50, 200, 800); @printf(" %7.2f", pause(gb, mb, each)); end; println()
    end
end
@printf("2 GB array written whole, no garbage: young %.2f, full %.2f; unwritten: young %.2f, full %.2f\n",
        pause(2, 0, 960; written = true), pause(2, 0, 960; written = true, full = true), pause(2, 0, 960), pause(2, 0, 960; full = true))
# live objects, with no garbage
for k in (0, 10^5, 10^6, 4 * 10^6)
    KEEP[] = nothing; live = Any[Ref(i) for i in 1:k]; GC.gc(); GC.gc()
    f(full) = median([(g0 = Base.gc_num(); GC.gc(full); d = Base.GC_Diff(Base.gc_num(), g0); d.total_time / 1e6 / max(1, d.pause)) for _ in 1:7])
    @printf("%d live old objects, no garbage: young %.2f, full %.2f\n", k, f(false), f(true)); GC.@preserve live nothing; SINK[] = length(live)
end
