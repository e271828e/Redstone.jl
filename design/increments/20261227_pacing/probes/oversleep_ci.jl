# How long `sleep` overshoots its request, in ms, over 300 sleeps a row. On Windows a second pass asks
# for a timer resolution of 1 ms first. It needs Julia alone:
#     julia --startup-file=no oversleep_ci.jl
overshoot(s) = (t = time_ns(); sleep(s); (time_ns() - t) / 1e6 - 1e3s)
r(x) = lpad(round(x; digits = 2), 6)
function pass(label)
    foreach(_ -> overshoot(0.002), 1:20)
    for ms in (2, 7, 17)
        v = sort!([overshoot(ms / 1000) for _ in 1:300])
        println(label, "  request ", lpad(ms, 2), " ms  min ", r(v[1]), "  median ", r(v[150]), "  p95 ", r(v[285]),
                "  worst ", r(v[end]), "  past 3 ms ", lpad(count(>(3), v), 3), "  past 4 ms ", lpad(count(>(4), v), 3))
    end
end
println(Sys.MACHINE, ", Julia ", VERSION, ", ", Sys.CPU_THREADS, " threads, kernel ", Sys.KERNEL)
Sys.iswindows() && println("Windows ", Sys.windows_version())
pass("default ")
if Sys.iswindows()
    code = ccall((:timeBeginPeriod, "winmm"), stdcall, UInt32, (UInt32,), 1)
    println("timeBeginPeriod(1) returned ", code, " (0 is success)")
    pass("1 ms    ")
    ccall((:timeEndPeriod, "winmm"), stdcall, UInt32, (UInt32,), 1)
    pass("restored")
end
