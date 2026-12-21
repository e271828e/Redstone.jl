# sigatomic_yield.jl: does a task that yields inside `sigatomic_begin` keep its
# count to itself, across yields and threads, and does a forced SIGINT respect it?
#   julia -t 1 --startup-file=no sigatomic_yield.jl     and again under -t 4
# A task whose count is 0 throws at `sigatomic_end`; one that inherited a leaked
# count does not.
end_reads(task_count) = [Threads.@spawn(try Base.sigatomic_end(); :leaked catch; :clean end)
                         for _ in 1:task_count]

masked = Threads.@spawn begin
    Base.sigatomic_begin()
    threads_seen = Int[]
    for _ in 1:2000
        push!(threads_seen, Threads.threadid())
        yield()
    end
    Base.sigatomic_end()        # throws if the count stayed on another thread
    sort(unique(threads_seen))
end
others = end_reads(200)
println("nthreads ", Threads.nthreads(), ": masked task ran on threads ", fetch(masked),
        " and ended its mask; other tasks meanwhile: ", unique(fetch.(others)))

# A forced interrupt: SIGINTs 50 ms apart into a masked span on thread 1.
Base.exit_on_sigint(false)
Base.sigatomic_begin()
landed = try
    for _ in 1:8
        ccall(:kill, Cint, (Cint, Cint), getpid(), Cint(2))
        started = time()
        while time() - started < 0.05 end
    end
    :all_deferred
catch err
    err isa InterruptException ? :thrown_inside_the_mask : rethrow()
end
at_end = try
    Base.sigatomic_end(); :nothing_at_the_end
catch err
    err isa InterruptException ? :raised_at_the_end : (err isa ErrorException ? Symbol(err.msg) : rethrow())
end
println("8 SIGINTs into a masked span: ", landed, ", then ", at_end)
