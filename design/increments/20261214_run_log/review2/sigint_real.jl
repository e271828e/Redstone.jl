# Ctrl-C at random instants of a sweep of doors, at an ordinary size. After each,
# a collection: what stays mapped beyond the live log is leaked for good.
include("defs.jl")
Base.exit_on_sigint(false)
const MASK = get(ENV, "MASK", "0") == "1"
MASK && @eval Redstone function _collect_dropped_logs(total::Integer)
    LOG_MAPPED[] - LOG_KEPT[] ≥ Int(total) ÷ 16 || return false
    LOG_KEPT[] = LOG_MAPPED[]
    disable_sigint(GC.gc)
    true
end
const FR = parse(Int, get(ENV, "FRAMES", "300"))
sim = Simulation(model(160); Δt_frame = 1//1000)
door() = init!(sim; log_max = 16000)        # 1.25 GB reserved: every door collects
door(); step!(sim; frames = FR)
settle() = (while true; try GC.enable(true); GC.gc(); GC.gc(); sleep(0.02); break; catch; end; end)
trials = parse(Int, get(ENV, "N", "60")); leaks = 0; hit = 0; swallowed = 0; live = Redstone._reservation_bytes(sim.run.log)
settle(); base = Redstone.LOG_MAPPED[] - live; fp0 = footprint()
for i in 1:trials
    try
        run(pipeline(`sh -c "sleep $(0.05 + 0.1rand()); kill -INT $(getpid())"`); wait = false)
        t1 = time(); while time() - t1 < 0.5; door(); step!(sim; frames = FR); end
        global swallowed += 1
    catch err
        global hit += 1
    end
    while true; try settle(); door(); step!(sim; frames = FR); settle(); break; catch; end; end
    extra = Redstone.LOG_MAPPED[] - live - base
    extra > 0 && (println("trial $i leaks ", mb(extra)); global leaks += 1; global base += extra)
end
println("mask=$MASK frames=$FR interrupts=$hit swallowed=$swallowed leaking=$leaks leaked for good ", mb(base), " MB of addresses; footprint $fp0 -> ", footprint(), " MB")
