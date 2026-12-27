# The overshoot of `sleep` on macOS, before and after a request for prompt timers. A display that changes state
# during a run shows in it. The label only marks the rows. It needs Julia alone:
#     julia --startup-file=no display_change.jl <label> activity|policy
using Libdl
const (LABEL, KIND) = ARGS
overshoot(s) = (t = time_ns(); sleep(s); (time_ns() - t) / 1e6 - 1e3s)
r(x) = lpad(round(x; digits = 2), 6)
function pass(label)
    foreach(_ -> overshoot(0.002), 1:20)
    for ms in (2, 7, 17)
        v = sort!([overshoot(ms / 1000) for _ in 1:150])
        println("display ", LABEL, "  ", rpad(label, 18), " request ", lpad(ms, 2), " ms  median ", r(v[75]), "  p95 ", r(v[143]),
                "  worst ", r(v[end]), "  past 3 ms ", lpad(count(>(3), v), 3))
    end
end
pass("as is")
if KIND == "activity"
    dlopen("/System/Library/Frameworks/Foundation.framework/Foundation")
    cls(n) = ccall(:objc_getClass, Ptr{Cvoid}, (Cstring,), n)
    sel(n) = ccall(:sel_registerName, Ptr{Cvoid}, (Cstring,), n)
    info = ccall(:objc_msgSend, Ptr{Cvoid}, (Ptr{Cvoid}, Ptr{Cvoid}), cls("NSProcessInfo"), sel("processInfo"))
    why = ccall(:objc_msgSend, Ptr{Cvoid}, (Ptr{Cvoid}, Ptr{Cvoid}, Cstring), cls("NSString"), sel("stringWithUTF8String:"), "paced run")
    token = ccall(:objc_msgSend, Ptr{Cvoid}, (Ptr{Cvoid}, Ptr{Cvoid}, UInt64, Ptr{Cvoid}), info,
                  sel("beginActivityWithOptions:reason:"), 0xFF00000000 | 0x00FFFFFF, why)     # LatencyCritical | UserInitiated
    println("activity token ", token == C_NULL ? "NULL" : "ok")
    ccall(:objc_msgSend, Ptr{Cvoid}, (Ptr{Cvoid}, Ptr{Cvoid}), token, sel("retain"))
    pass("latency activity")
    ccall(:objc_msgSend, Cvoid, (Ptr{Cvoid}, Ptr{Cvoid}, Ptr{Cvoid}), info, sel("endActivity:"), token)
    pass("activity ended")
else
    # mach/task_policy.h: TASK_BASE_QOS_POLICY = 8, latency tier 0 = (0xFF << 16) | 1, throughput unspecified = 0
    policy = Int32[(0xFF << 16) | 1, 0]
    task = unsafe_load(cglobal(:mach_task_self_, UInt32))
    println("task_policy_set returned ", ccall(:task_policy_set, Cint, (UInt32, UInt32, Ptr{Int32}, UInt32), task, 8, policy, 2))
    pass("latency tier 0")
end
