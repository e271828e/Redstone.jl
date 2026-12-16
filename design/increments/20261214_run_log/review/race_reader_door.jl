# A reader on another thread while the calling task runs doors: does any read
# reach a released (unmapped) page? A segfault ends the process with signal 11.
include(joinpath(@__DIR__, "thin_fuzz_setup.jl"))
println("threads: ", Threads.nthreads()); flush(stdout)
const STOP = Threads.Atomic{Bool}(false)
const READS = Threads.Atomic{Int}(0)
const REFUSED = Threads.Atomic{Int}(0)
const OTHER = Ref{Any}(nothing)
which = get(ENV, "READER", "series")
reader = Threads.@spawn begin
    while !STOP[]
        try
            if which == "series"
                s = series(sim, reads(y = get_output("c", :y)))
            elseif which == "status"
                s = status_series(sim)
            else
                s = sprint(show, MIME"text/plain"(), sim)
            end
            Threads.atomic_add!(READS, 1)
        catch err
            err isa DiagnosticError ? Threads.atomic_add!(REFUSED, 1) : (OTHER[] = err)
        end
    end
end
for k in 1:parse(Int, get(ENV, "ROUNDS", "200"))
    init!(sim, set(u = (in = 1.0,)); log_max = 4096)
    step!(sim; frames = 4000)
    k % 20 == 0 && (println("round $k reads=$(READS[]) refused=$(REFUSED[]) other=$(OTHER[])"); flush(stdout))
end
STOP[] = true; wait(reader)
println("done reads=$(READS[]) refused=$(REFUSED[]) other=$(OTHER[])")
