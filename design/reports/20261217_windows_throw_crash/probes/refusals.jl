# Redstone's own refusals, over and over, beside a live run on another thread.
# Usage: refusals.jl <case> <seconds> <collect: yes|no>. `VEH_DLL` as in probe.jl.
Sys.iswindows() && ccall((:SetErrorMode, "kernel32"), stdcall, UInt32, (UInt32,), 0)
using Redstone
import Redstone: Simulation, init!, set, run!, stop!, lifecycle, signal, state, step!, overlay!
const CASE, SECONDS, COLLECT = ARGS[1], parse(Float64, ARGS[2]), ARGS[3] == "yes"
const VEH = get(ENV, "VEH_DLL", "")
isempty(VEH) || println("handler installed: ", ccall((:install, VEH), Cint, (Ptr{Cvoid},),
                                                      cglobal((:__julia_personality, "libjulia-internal"))))
const CONDITION = set(u = (disturbance = 0.0,))
refused(f) = try f(); false catch err err isa Redstone.DiagnosticError || rethrow(); true end
function hammer(sim, f)
    n, t0, shown = 0, time(), time()
    while time() - t0 < SECONDS
        refused(f) || error("not refused")
        n += 1
        time() - shown > 10 && (shown = time(); println("$n refusals, $(Base.gc_num().pause) collections"); flush(stdout))
    end
    n
end
sim = Simulation(Redstone.workload_loop(); Δt_frame = 1//1000)
init!(sim, CONDITION)
task = Threads.@spawn run!(sim; t_end = Inf)
while lifecycle(sim) !== :running; sleep(0.001); end
COLLECT && Threads.@spawn :interactive while true; GC.gc(false); yield(); end
const CASES = Dict("init" => () -> init!(sim, CONDITION), "run" => () -> run!(sim; t_end = 2.0),
                   "overlay" => () -> overlay!(sim, CONDITION), "step" => () -> step!(sim))
n = hammer(sim, CASES[CASE])
println("$n refusals, $(Base.gc_num().pause) collections")
isempty(VEH) || println("safepoint faults claimed: ", ccall((:count, VEH), Clong, ()))
println("=== done"); flush(stdout)
stop!(sim); wait(task)
