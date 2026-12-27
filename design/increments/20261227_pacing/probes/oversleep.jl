# How long `sleep` overshoots its request, in ms: median, 95th percentile and worst of 300.
overshoot(s) = (t = time_ns(); sleep(s); (time_ns() - t) / 1e6 - 1e3s)
foreach(_ -> overshoot(0.002), 1:20)
for ms in (2, 7, 17)
    v = sort!([overshoot(ms / 1000) for _ in 1:300])
    println(ARGS[1], "  request ", lpad(ms, 2), " ms  median ", round(v[150]; digits = 2), "  p95 ", round(v[285]; digits = 2),
            "  worst ", round(v[end]; digits = 2), "  past 3 ms ", count(>(3), v))
end
