# ARM=valid: doors that collect. ARM=refused: refusals. After each interrupt, two
# collections; what the count keeps beyond the live log has lost its finalizer.
include("defs.jl")
Base.exit_on_sigint(false)
const ARM = ENV["ARM"]; const L = parse(Int, get(ENV, "L", "40"))
MASK = get(ENV, "MASK", "none")
MASK in ("gc", "both") && @eval Redstone function _collect_dropped_logs(total::Integer)
    LOG_MAPPED[] - LOG_KEPT[] ≥ Int(total) ÷ 16 || return false
    LOG_KEPT[] = LOG_MAPPED[]
    disable_sigint(GC.gc)
    true
end
MASK in ("map", "both") && @eval Redstone _reserved(::Type{A}, dims::Tuple) where {A<:Array} =
    prod(dims) == 0 ? A(undef, dims) : disable_sigint(() -> _mapped(A, dims, prod(dims) * sizeof(eltype(A))))
sim = Simulation(small(); Δt_frame = 1//10); init!(sim)
live() = Redstone._reservation_bytes(sim.run.log)
function burst()
    t1 = time()
    while time() - t1 < 0.4
        if ARM == "valid"
            Redstone.LOG_KEPT[] = Redstone.LOG_MAPPED[] - Int(Sys.total_memory()) ÷ 16
            init!(sim)
        else
            try init!(sim; log_max = 2^L) catch err; err isa InterruptException && rethrow() end
        end
    end
end
try burst() catch end
const SER = Int[]; const WHO = Any[]; hits = 0; ingc = 0; leaks = 0; lost = 0; names = Dict{String,Int}()
tend = time() + parse(Float64, get(ENV, "SECS", "45"))
killer = run(pipeline(`sh -c "for i in \$(seq 1 $(200)); do sleep 0.14; kill -INT $(getpid()) || exit; done"`); wait = false)
while time() < tend && process_running(killer)
try
    caught = nothing
    try
        burst()
    catch err
        global hits += 1
        any(f -> f.func === :gc, stacktrace(catch_backtrace())) && (global ingc += 1)
        caught = [string(f.func, ":", f.line) for f in stacktrace(catch_backtrace())][1:min(end, 7)]
    end
    while true; try GC.gc(); GC.gc(); break; catch; end; end
    push!(SER, Redstone.LOG_MAPPED[] ÷ max(1, live())); caught === nothing || push!(WHO, (length(SER), caught[1]))
    extra = Redstone.LOG_MAPPED[] - live() - lost
    if extra != 0
        global leaks += 1; global lost += extra
        k = caught === nothing ? "not thrown" : join(caught, " < ")
        names[k] = get(names, k, 0) + 1
    end
catch; end
end
while process_running(killer); try sleep(0.1) catch end; end
println("arm=$ARM mask=$MASK interrupts=$hits (thrown in gc $ingc) leaking=$leaks lost=$(mb(lost)) MB")
for (k, n) in names; println("  ", n, " x ", k); end

println("logs mapped after each round's two collections: ", SER[1:min(end, 60)])
println("last ", SER[max(1, end-5):end])
k = findfirst(>(1), SER); println("first excess at round ", k, k === nothing ? "" : string(" ", filter(w -> abs(w[1] - k) ≤ 2, WHO)))
st(l) = println(rpad(l, 40), "in_finalizer ", GC.in_finalizer(), " ", "logs mapped ", Redstone.LOG_MAPPED[] ÷ max(1, live()), " pending ", unsafe_load(cglobal(:jl_gc_have_pending_finalizers, Cint)))
st("at rest"); GC.gc(); st("GC.gc()"); sleep(0.2); GC.gc(); st("sleep, GC.gc()")
lock(() -> nothing, ReentrantLock()); st("a lock released")
fetch(Threads.@spawn GC.gc()); sleep(0.2); st("GC.gc() on another task")
fetch(Threads.@spawn (lock(() -> nothing, ReentrantLock()))); sleep(0.2); st("a lock released on another task")
for i in 1:20; init!(sim); end; GC.gc(); st("20 more doors, GC.gc()")
println("footprint ", footprint())
