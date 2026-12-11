# How a 5.4 GB undef block behaves: time, RSS, GC accounting, first-touch cost per 80 KB row.
rss() = round(Int, parse(Int, split(read(`ps -o rss= -p $(getpid())`, String))[1]) / 1024)
GC.gc()
println("before: rss_mb=", rss(), " live_mb=", Base.gc_live_bytes() >> 20)
n = 10304 * 65538
t = @elapsed (block = Vector{Float64}(undef, n))
println("alloc 5.4GB: ", round(t * 1e6, digits = 1), " us  rss_mb=", rss(), " live_mb=", Base.gc_live_bytes() >> 20)
GC.gc(false); GC.gc()
println("after gc: live_mb=", Base.gc_live_bytes() >> 20, " rss_mb=", rss())
src = rand(10304)
times = Float64[]
for r in 1:2000
    t0 = time_ns()
    copyto!(block, (r - 1) * 10304 + 1, src, 1, 10304)
    push!(times, (time_ns() - t0) / 1e3)
end
sort!(times)
println("first touch per row us: p50=", times[1000], " p99=", times[1980], " max=", times[end])
times2 = Float64[]
for r in 1:2000
    t0 = time_ns()
    copyto!(block, (r - 1) * 10304 + 1, src, 1, 10304)
    push!(times2, (time_ns() - t0) / 1e3)
end
sort!(times2)
println("warm per row us: p50=", times2[1000], " p99=", times2[1980], " max=", times2[end])
println("rss_mb=", rss())
# GC pause with the block alive: young and full
s = Base.gc_num(); t = @elapsed GC.gc(false); println("young gc ms=", round(t*1e3, digits=3))
t = @elapsed GC.gc(true); println("full gc ms=", round(t*1e3, digits=3))
# number of young collections triggered by small allocation churn with block alive vs not
function churn(n)
    g0 = Base.gc_num().pause
    acc = 0
    for i in 1:n
        v = Vector{UInt8}(undef, 80_000); acc += length(v)
    end
    Base.gc_num().pause - g0
end
churn(10)
println("gcs per 20000 x 80KB with block alive: ", churn(20000))
block = nothing; GC.gc(); GC.gc()
println("gcs per 20000 x 80KB without block: ", churn(20000))
