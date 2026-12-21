# What a clean stage!(sim, …) allocates when the roster's lock is contended.
using Redstone, Profile
import Redstone: stage!, Simulation, Group, init!, set, step!, Library, attach!, detach!, AbstractDevice, AbstractBinding, loop, is_input, claims
struct Dev <: AbstractDevice end
loop(::Dev, handle) = nothing
struct Bind <: AbstractBinding end
is_input(::Bind) = true
claims(::Bind) = ("a",)
mk() = (sim = Simulation(Group((; g = Library.SumJunction{Float64,2}()); input_wires = ("a"=>"g/in1","b"=>"g/in2")); Δt_frame=1//10);
        init!(sim, set(u=(a=0.0,b=0.0))); sim)
bytes() = (r = Ref{Int64}(0); Base.gc_bytes(r); r[])
function hammer(sim, n, waits)
    lk = sim.data_plane.claimedby.lock
    w = 0
    for i in 1:n
        w += islocked(lk)
        stage!(sim, "b" => Float64(i))
    end
    Threads.atomic_add!(waits, w)
    nothing
end
function hold(lk, stop, spins, count)
    c = 0
    while !stop[]
        lock(lk)
        for _ in 1:spins; ccall(:jl_cpu_pause, Cvoid, ()); end
        unlock(lk)
        c += 1
        GC.safepoint()
    end
    count[] = c
    nothing
end
function row(name, sim, stagers, n; spins = 0)
    waits, stop, count = Threads.Atomic{Int}(0), Threads.Atomic{Bool}(false), Threads.Atomic{Int}(0)
    lk = sim.data_plane.claimedby.lock
    b0 = bytes()
    holder = spins > 0 ? Threads.@spawn(hold(lk, stop, spins, count)) : nothing
    ts = [Threads.@spawn(hammer(sim, n, waits)) for _ in 1:stagers]
    foreach(wait, ts); stop[] = true; holder === nothing || wait(holder)
    b = bytes() - b0
    println(rpad(name, 52), " calls ", stagers*n, "  found locked ", waits[], "  bytes ", b, "  B/call ", round(b/(stagers*n), digits=4))
end
sim = mk()
println("threads ", Threads.nthreads())
for pass in 1:2
    pass == 1 || println("-- warmed")
    N = pass == 1 ? 1000 : 200_000
    row("one stager, uncontended", sim, 1, N)
    row("two stagers", sim, 2, N)
    row("four stagers", sim, 4, N)
    row("eight stagers", sim, 8, N)
    row("one stager, a holder of about 1 µs", sim, 1, N; spins = 50)
    row("one stager, a holder of about 100 µs", sim, 1, N ÷ 100 + 1; spins = 5000)
end
# Deterministic: the stager parked on the lock, then released. Every allocation by site.
function parked_once(sim)
    lk = sim.data_plane.claimedby.lock
    lock(lk)
    t = Threads.@spawn stage!(sim, "b" => 3.0)
    while !istaskdone(t)
        lock(lk.cond_wait); q = t.queue === lk.cond_wait.waitq; unlock(lk.cond_wait)
        q && break
        yield()
    end
    done = istaskdone(t)
    unlock(lk); wait(t); !done
end
parked_once(sim)
Profile.Allocs.clear()
GC.gc()
Profile.Allocs.@profile sample_rate=1 for _ in 1:1000; parked_once(sim); end
function sites(filterfn)
    res = Profile.Allocs.fetch()
    tally = Dict{String,Tuple{Int,Int}}()
    for a in res.allocs
        frames = [string(f.func) for f in a.stacktrace]
        filterfn(frames) || continue
        key = string(a.type, " @ ", join(filter(f -> !startswith(f, "jl_") && !startswith(f,"ijl_") && !startswith(f,"_"), frames)[1:min(end,7)], " < "))
        (c, b) = get(tally, key, (0, 0)); tally[key] = (c + 1, b + a.size)
    end
    for (k, v) in sort(collect(tally); by = x -> -x[2][2])[1:min(end,8)]; println("  ", v, "  ", k); end
    isempty(tally) && println("  none")
end
println("1000 parked stages, allocations under stage!:")
sites(fr -> any(startswith("stage!"), fr))
# A roster change beside a stager, by site.
dev = Dev()
sim2 = Simulation(Group((; g = Library.SumJunction{Float64,2}()); input_wires = ("a"=>"g/in1","b"=>"g/in2")); Δt_frame=1//10)
w = Threads.Atomic{Int}(0)
hammer(sim2, 10, w); attach!(sim2, dev, Bind()); hammer(sim2, 10, w); detach!(sim2, dev)
stop = Threads.Atomic{Bool}(false)
Profile.Allocs.clear()
Profile.Allocs.@profile sample_rate=1 begin
    t = Threads.@spawn begin c = 0; while !stop[]; hammer(sim2, 100, w); c += 100; end; c end
    for _ in 1:300; attach!(sim2, dev, Bind()); detach!(sim2, dev); end
    stop[] = true
    calls = fetch(t)
end
println("600 roster changes beside ", calls, " stages, found locked ", w[], "; allocations under stage!:")
sites(fr -> any(startswith("stage!"), fr))
