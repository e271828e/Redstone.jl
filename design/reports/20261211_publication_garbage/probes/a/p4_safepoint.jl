# Probe 4: does a compiled, non-allocating body reach a safepoint, and where? A worker thread
# runs a body for about 40 ms; the main thread requests a young collection 5 ms in and reads
# the collector's own time-to-safepoint.
using Base.Threads
@noinline leaf(x::Float64) = muladd(x, 1.0000001, 1e-9)            # a call, no allocation
@noinline function tight(n)                                       # no call in the loop
    acc = 0.0
    for i in 1:n; acc = muladd(acc, 1.0000001, Float64(i) * 1e-12); end
    acc
end
@noinline function calls(n)                                       # a non-inlined call per iteration
    acc = 0.0
    for i in 1:n; acc = leaf(acc); end
    acc
end
@noinline function ccalls(n)                                      # a ccall per iteration
    acc = UInt64(0)
    for _ in 1:n; acc += time_ns() & 0x1; end
    acc
end
@noinline function polled(n)                                      # the harness's spin, polling
    acc = UInt64(0)
    for _ in 1:n; acc += time_ns() & 0x1; GC.safepoint(); end
    acc
end
@noinline function outer(n, m)                                    # many short calls of a tight body
    acc = 0.0
    for _ in 1:m; acc += tight(n); end
    acc
end
const SINK = Ref{Any}(nothing)
function calibrate(f, target_s)
    n = 1000
    while true
        t = @elapsed f(n)
        t > 0.004 && return round(Int, n * target_s / t)
        n *= 4
    end
end
function trial(name, f)
    f()
    started = Atomic{Bool}(false); done = Atomic{Bool}(false)
    t_body = Ref(0.0)
    task = Task(() -> begin
        started[] = true
        t0 = time_ns(); SINK[] = f(); t_body[] = (time_ns() - t0) / 1e6
        done[] = true
    end)
    task.sticky = true; ccall(:jl_set_task_tid, Cint, (Any, Cint), task, 2); schedule(task)
    while !started[]; end
    t0 = time_ns(); while time_ns() - t0 < 5_000_000; end
    treq = time_ns(); GC.gc(false); tgc = (time_ns() - treq) / 1e6
    body_done_first = done[]
    wait(task)
    tts = Base.gc_num().time_to_safepoint / 1e6
    println(rpad(name, 34), " body ", lpad(round(t_body[], digits = 1), 5), " ms   GC.gc returned after ",
            lpad(round(tgc, digits = 2), 6), " ms   time_to_safepoint ", lpad(round(tts, digits = 3), 7),
            " ms   body finished first: ", body_done_first)
end
for (name, f) in (("tight loop, no call", tight), ("loop calling a @noinline leaf", calls),
                  ("loop calling time_ns (ccall)", ccalls), ("loop with GC.safepoint()", polled))
    n = calibrate(f, 0.040)
    trial(name, () -> f(n))
end
let n = calibrate(tight, 0.0001)                                  # 100 µs bodies, 400 of them
    trial("400 calls of a 100 µs tight body", () -> outer(n, 400))
end
