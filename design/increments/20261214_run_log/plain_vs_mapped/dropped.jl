using Mmap, Printf, Statistics
const KEEP = Ref{Any}(nothing); const SINK = Ref{Any}(nothing); const LIVE = Any[nothing for _ in 1:2000]
gc(full) = (g0 = Base.gc_num(); GC.gc(full); d = Base.GC_Diff(Base.gc_num(), g0); d.total_time / 1e6)
# every automatic collection of a churn on its own: (pause ms, MB allocated since the last, full)
function churn(bytes)
    out = Tuple{Float64,Float64,Bool}[]; g0 = Base.gc_num(); last = 0
    for i in 1:(bytes ÷ 1024)
        LIVE[mod1(i, 2000)] = Vector{UInt8}(undef, 960)
        g = Base.gc_num()
        if g.pause != g0.pause
            push!(out, ((g.total_time - g0.total_time) / 1e6, (i - last) * 1024 / 2^20, g.full_sweep != g0.full_sweep)); g0 = g; last = i
        end
    end
    out
end
function report(name, out)
    ys = [o for o in out if !o[3]]; fs = [o for o in out if o[3]]
    @printf("%-28s young %3d: median %.2f, max %.2f ms, median %.0f MB, max %.0f MB | full %d: %s\n", name, length(ys), median(first.(ys)), maximum(first.(ys)),
        median(getindex.(ys, 2)), maximum(getindex.(ys, 2)), length(fs), join([@sprintf("%.2f ms after %.0f MB", f[1], f[2]) for f in fs], ", "))
end
churn(10^8); GC.gc(); GC.gc()
println("longest pause before anything is measured: ", round(Base.gc_num().max_pause / 1e6; digits = 2), " ms")
log = Mmap.mmap(Vector{Float64}, round(Int, 5.4 * 2^27); shared = false)
for (name, gb) in (("mapped log alone", 0.0), ("mapped log + 0.05 GB plain", 0.05), ("mapped log + 5.4 GB plain", 5.4))
    KEEP[] = gb == 0 ? nothing : Vector{Float64}(undef, round(Int, gb * 2^27)); GC.gc(); GC.gc()
    report(name, churn(4 * 2^30))
end
# the collection that frees a dropped plain array, written whole, with no other garbage
KEEP[] = nothing; GC.gc(); GC.gc()
@noinline make(n) = (KEEP[] = fill(1.0, n); nothing)
for mb in (0, 50, 500, 2000)
    y = Float64[]; f = Float64[]
    for _ in 1:7
        make(mb * 2^17); KEEP[] = nothing; push!(y, gc(false))            # dropped while young
        make(mb * 2^17); GC.gc(); GC.gc(); KEEP[] = nothing; push!(f, gc(true))   # dropped once old
    end
    @printf("frees a written %4d MB array: young %.2f ms (max %.2f), full %.2f ms (max %.2f)\n", mb, median(y), maximum(y), median(f), maximum(f))
end
println(length(log))
