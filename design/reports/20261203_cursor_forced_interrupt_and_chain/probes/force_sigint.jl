# A forced interrupt inside a frame, under the mask `run!` holds (§12.4): which
# component does the catch's frame name, and where did the throw land?
#     julia --startup-file=no -t 1 --project=<Redstone> force_sigint.jl v5 clc <pidfile>
# The caller sends SIGINT in a burst once the pid file exists.
using StaticArrays
include(joinpath(@__DIR__, "ab_fixtures.jl"))
include(joinpath(@__DIR__, "mixed_fixtures.jl"))
wrapper = load_variant(ARGS[1])
Core.eval(wrapper, mixed_fixtures)
Core.eval(wrapper, quote
    function spin!(model)
        k = 0
        while true
            k += 1
            frame!(model, k)
        end
    end
end)
Base.exit_on_sigint(false)
Base.invokelatest() do
    pattern = ARGS[2]
    model = wrapper.mixed_model(pattern, 200_000_000)
    paths = [c.path for c in model.deployment.build.structure.components]
    for k in 1:3; wrapper.frame!(model, k); end
    model = wrapper.mixed_model(pattern, 200_000_000)
    Base.sigatomic_begin()
    write(ARGS[3], string(getpid()))
    try
        wrapper.spin!(model)
    catch err
        Base.sigatomic_end()
        frame = err.cursor
        top = [string(f.func, " ", basename(string(f.file)), ":", f.line, f.inlined ? " [inlined]" : "")
               for f in stacktrace(catch_backtrace())][1:min(end, 6)]
        println("RESULT ", ARGS[1], " ", pattern, " cause ", typeof(err.cause),
                " component ", repr(frame.path), " fn ", frame.fn, " phase ", frame.phase)
        println("  components ", paths)
        foreach(l -> println("  at ", l), top)
    end
end
