# Does Ctrl-C on this Julia still follow the 1.13 delivery that §12.4 rests on?
# Usage: julia -t N sigint_semantics.jl masked | unmasked | forced | observe | observe_masked
# Unix only: the process sends itself SIGINT with `kill`.

pending() = unsafe_load(cglobal(:jl_signal_pending, Cint))
say(s) = ccall(:jl_safe_printf, Cvoid, (Cstring, Cstring...), "[%s] %s\n", ARGS[1], s)
send() = ccall(:kill, Cint, (Cint, Cint), getpid(), 2)
function spin(pred, secs = 5.0)
    t = time() + secs
    while !pred() && time() < t
    end
    pred()
end

Base.exit_on_sigint(false)
case = ARGS[1]
say("VERSION $(VERSION), nthreads $(Threads.nthreads())")

if case == "masked"
    # A signal under the mask is recorded, and the unmask raises it.
    Base.sigatomic_begin()
    send()
    say("pending word set under the mask: $(spin(() -> pending() != 0))")
    x = 0
    for i in 1:10^7              # safepoints under the mask
        global x += i % 3
        i % 10^6 == 0 && GC.safepoint()
    end
    say("ran a masked loop to its end, pending still $(pending())")
    try
        Base.sigatomic_end()
        say("sigatomic_end returned without throwing")
    catch err
        say("sigatomic_end threw $(typeof(err))")
    end
elseif case == "unmasked"
    # A signal with no mask raises at the next safepoint of plain computation.
    try
        send()
        t = time() + 5
        while time() < t
            GC.safepoint()
        end
        say("the loop ran to its end: no throw")
    catch err
        say("plain computation threw $(typeof(err))")
    end
elseif case == "forced"
    # Repeated signals in a short window force the throw through the mask.
    Base.sigatomic_begin()
    try
        for i in 1:12
            send()
            t = time() + 0.05
            while time() < t
                GC.safepoint()
            end
        end
        say("twelve signals under the mask: no throw")
    catch err
        say("the mask was forced: $(typeof(err))")
    end
elseif case == "observe" || case == "observe_masked"
    # A SignalCondition on SIGINT (1.14) observes; does the throw still come?
    seen = Threads.Atomic{Int}(0)
    sc = Base.SignalCondition(Base.SIGINT) do _
        Threads.atomic_add!(seen, 1)
    end
    masked = case == "observe_masked"
    masked && Base.sigatomic_begin()
    try
        send()
        if masked
            # the callback needs the event loop: yield under the mask
            t = time() + 2
            while seen[] == 0 && time() < t
                yield()
            end
        else
            sleep(2)
        end
        say("no throw; the callback ran $(seen[]) time(s); pending $(pending())")
    catch err
        say("threw $(typeof(err)); the callback ran $(seen[]) time(s)")
    end
    if masked
        try
            Base.sigatomic_end()
            say("sigatomic_end returned without throwing")
        catch err
            say("sigatomic_end threw $(typeof(err)); the callback ran $(seen[]) time(s)")
        end
    end
    close(sc)
end
say("end")
