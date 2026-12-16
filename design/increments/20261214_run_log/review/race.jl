# A reader on another thread while the calling task runs doors and steps: does any read
# reach unmapped storage? A segfault ends the process. READER = series | status | show,
# SECONDS the probe's length, LOGMAX the doors' bound ("Inf" for none).
include(joinpath(@__DIR__, "..", "setup.jl"))
println("threads: ", Threads.nthreads()); flush(stdout)
sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
init!(sim, set(u = (in = 0.0,)))
const STOP = Threads.Atomic{Bool}(false)
const READS = Threads.Atomic{Int}(0)
const REFUSED = Threads.Atomic{Int}(0)
const ERRORS = Dict{String,Int}()
const ERRLOCK = ReentrantLock()
const which = get(ENV, "READER", "series")
const FRAMES = parse(Int, get(ENV, "FRAMES", "2000"))
const SAMPLE = Ref{Any}(nothing)
const SECONDS = parse(Float64, get(ENV, "SECONDS", "100"))
const LOGMAX = get(ENV, "LOGMAX", "4096") == "Inf" ? Inf : parse(Int, get(ENV, "LOGMAX", "4096"))
reader = Threads.@spawn begin
    while !STOP[]
        try
            if which == "series"
                s = series(sim, reads(y = get_output("c", :y)))
                length(s.t) == length(s.y) || error("torn series")
            elseif which == "status"
                s = status_series(sim)
            else
                s = sprint(show, MIME"text/plain"(), sim)
            end
            Threads.atomic_add!(READS, 1)
        catch err
            if err isa DiagnosticError
                Threads.atomic_add!(REFUSED, 1)
            else
                key = string(nameof(typeof(err)))
                SAMPLE[] === nothing && (SAMPLE[] = sprint(showerror, err, catch_backtrace())[1:min(end, 1500)])
                @lock ERRLOCK ERRORS[key] = get(ERRORS, key, 0) + 1
            end
        end
    end
end
t0 = time(); k = 0
while time() - t0 < SECONDS
    global k += 1
    init!(sim, set(u = (in = 1.0,)); log_max = LOGMAX)
    FRAMES > 0 && step!(sim; frames = FRAMES)
    k % 50 == 0 && (println("round $k reads=$(READS[]) refused=$(REFUSED[]) errors=$(ERRORS) mapped=$(Redstone.LOG_MAPPED[] ÷ 2^20) MiB"); flush(stdout))
end
STOP[] = true; wait(reader)
SAMPLE[] === nothing || println("SAMPLE ", SAMPLE[])
println("DONE $which rounds=$k reads=$(READS[]) refused=$(REFUSED[]) errors=$(ERRORS) in $(round(time() - t0)) s")
