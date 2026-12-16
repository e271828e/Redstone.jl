# Real SIGINTs on a loop of doors that collect, each door below the mark's limit forced.
include("defs.jl")
using Redstone: lifecycle
Base.exit_on_sigint(false)
sim = Simulation(small(); Δt_frame = 1//10); init!(sim); step!(sim; frames = 2)
killer = run(pipeline(`sh -c "for i in \$(seq 1 400); do sleep 0.1; kill -INT $(getpid()) || exit; done"`); wait = false)
hits = 0; kinds = Dict{String,Int}(); over = 0; t0 = time()
while time() - t0 < 60
    try
        Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16
        while time() - t0 < 60
            rand() < 0.5 ? init!(sim) : (try init!(sim; log_max = 2^40) catch err; err isa InterruptException && rethrow(); end)
            step!(sim; frames = 1)
            Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16
        end
    catch err
        global hits += 1; k = string(nameof(typeof(err))); kinds[k] = get(kinds, k, 0) + 1
    end
end
while process_running(killer); try sleep(0.2) catch end; end
println("interrupts ", hits, " ", kinds)
init!(sim); step!(sim; frames = 2); GC.gc(); GC.gc(); sleep(0.2)
println("at rest: count ", Redstone.LOG_MAPPED[], " own log ", Redstone._reservation_bytes(sim.run.log), " mark ", Redstone.LOG_KEPT[], " ", lifecycle(sim))
