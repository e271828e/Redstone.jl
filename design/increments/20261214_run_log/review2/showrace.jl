include("defs.jl")
using Redstone: overlay!, restore!, checkpoint, replay!, trace
sim = Simulation(small(); Δt_frame = 1//1000)
init!(sim; log_max = Inf); step!(sim; frames = 5)
const STOP = Threads.Atomic{Bool}(false)
secs = parse(Float64, get(ENV, "SECS", "60"))
errs = Dict{String,Int}()
shower = Threads.@spawn begin
    n = 0; io = IOBuffer()
    while !STOP[]
        try
            show(io, MIME"text/plain"(), sim); show(io, sim); take!(io)
        catch err
            k = sprint(showerror, err)[1:min(end, 120)]
            errs[k] = get(errs, k, 0) + 1
        end
        n += 1
    end
    n
end
driver = Threads.@spawn begin
    i = 0; t0 = time()
    while time() - t0 < secs
        i += 1
        lm = (Inf, 3, 64)[i % 3 + 1]
        init!(sim; log_max = lm); step!(sim; frames = 1 + i % 50)
        cp = checkpoint(sim)
        run!(sim; t_end = sim.model.exec.clock.t + 0.02)
        overlay!(sim; log_max = lm); step!(sim; frames = 3)
        restore!(sim, cp; log_max = lm); step!(sim; frames = 7)
        i % 5 == 0 && (replay!(sim, trace(sim)); nothing)
    end
    i
end
cycles = fetch(driver); STOP[] = true; shows = fetch(shower)
println("cycles=$cycles shows=$shows errors=", errs)
