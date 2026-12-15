# A real SIGINT landing while a door installs its run, after a roster change in `stopped`.
# Run with `--project=<tree>/test`, the tree's absolute path and the step in
# microseconds by which each trial delays the signal. The cold review hit the
# cut before the thunks once in about 175 trials.
include(joinpath(ARGS[1], "test", "repl.jl"))
using Redstone: set
Base.exit_on_sigint(false)
const N = 12
faces = ["f$i" for i in 1:2N]
wide() = Group(NamedTuple{Tuple(Symbol("s$i") for i in 1:N)}(Tuple(Sum() for _ in 1:N));
    input_wires = Tuple(faces[i] => "s$(cld(i,2))/$(isodd(i) ? "a" : "b")" for i in 1:2N))
u0 = set(u = NamedTuple{Tuple(Symbol.(faces))}(Tuple(0.0 for _ in faces)))
println("threads ", Threads.nthreads(), " ", Threads.nthreads(:interactive))
hits = Dict{Any,Int}()
for trial in 1:22
    s = Simulation(wide(); Δt_frame = 1//10)
    init!(s, u0); step!(s); 
    stop!(s); step!(s)
    # distinct writer type each time is not needed; the closure's first call compiles
    face = "f1"
    h = attach!(s, Pad("d"), Enumerated(faces[1:trial]...))
    old = s.run
    delay = trial * 20e-6
    armed = Threads.Atomic{Bool}(false)
    t = Threads.@spawn begin
        armed[] = true
        t0 = time_ns()
        while time_ns() - t0 < round(Int, trial * parse(Float64, ARGS[2]) * 1000); end
        ccall(:kill, Cint, (Cint, Cint), getpid(), Cint(2))
    end
    while !armed[]; yield(); end
    armed[] || error(); caught = nothing; returned = false
    try
        init!(s, u0); returned = true
        t1 = time(); while time() - t1 < 0.2; GC.safepoint(); end
        caught = :late
    catch e
        caught = e isa InterruptException ? (returned ? :after_door : :raw_interrupt) : typeof(e)
    end
    wait(t)
    lc = lifecycle(s)
    out = nothing
    if caught === :raw_interrupt && lc === :initialized
        other = "f24"
        stage!(s, other => 7.0); stage!(h, face => 5.0)
        out = try; step!(s); (:ran, signal(s,"",Symbol(face)), signal(s,"",Symbol(other)), lifecycle(s))
              catch e; (sprint(showerror, e)[1:min(end,160)], lifecycle(s)); end
    end
    k = (caught, lc, out); hits[k] = get(hits, k, 0) + 1
end
foreach(println, hits)
