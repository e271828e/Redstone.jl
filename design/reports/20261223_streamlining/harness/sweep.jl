# sweep.jl <tree> <scenario> [pairs]: a real SIGINT at every statement of the shutdown path.
using Redstone, Logging
const R = Redstone
import Redstone: AbstractDevice, AbstractBinding, Simulation, attach!, init!, set, run!, step!,
    running, loop, lifecycle, termination, wait_next_snapshot, DeviceJoinTimeout, LoopError, StepError
Base.exit_on_sigint(false)
pending() = unsafe_load(cglobal(:jl_signal_pending, Cint)) != 0
# --- ticks
const COUNT = Ref(0); const TARGETS = Int[]; const CALLER = Ref{Task}(); const WHERE = Vector{String}()
const HITS = String[]
function tick(place)
    isassigned(CALLER) && current_task() === CALLER[] || return
    COUNT[] += 1
    if COUNT[] in TARGETS
        push!(HITS, place)
        ccall(:kill, Cint, (Cint, Cint), getpid(), Cint(2))
        t = time_ns()
        while !pending() && time_ns() - t < 10^9; end
        pending() || println("signal lost at $place")
        GC.safepoint()                       # lands here where unmasked
    end
    nothing
end
instrument(x, name) = x
function instrument(ex::Expr, name)
    ex.head in (:quote, :macrocall, :->, :comprehension, :generator, :(=)) && ex.head !== :block && return ex
    args = Any[instrument(a, name) for a in ex.args]
    if ex.head === :block
        out = Any[]
        for a in args
            push!(out, a)
            a isa LineNumberNode && push!(out, :($(tick)($("$name:$(a.line)"))))
        end
        return Expr(:block, out...)
    end
    Expr(ex.head, args...)
end
const NAMES = (:_run_body!, :_tail!, :_finish!, :_init_devices!, :_advance!, :_interrupt_source, :step!,
               :_request_stop!, :_shutdown!, :_unblock!, :_report_join_timeout!, :_start_devices!, :_end_run!)
fname(ex) = ex isa Expr ? (ex.head in (:call, :where, :(::), :macrocall) ? fname(ex.args[1]) : nothing) : ex
function load_instrumented(tree)
    for file in ("control.jl", "devices.jl", "sim.jl")
        top = Meta.parseall(read(joinpath(tree, "src", file), String); filename = file)
        for ex in top.args
            ex isa Expr && ex.head === :macrocall && ex.args[1] == GlobalRef(Core, Symbol("@doc")) && (ex = ex.args[end])
            ex isa Expr && ex.head === :function && fname(ex.args[1]) in NAMES || continue
            fname(ex.args[1]) === :step! && !(length(ex.args[1].args) > 2) && continue
            Core.eval(R, Expr(:function, ex.args[1], instrument(ex.args[2], fname(ex.args[1]))))
        end
    end
end
# --- devices and models
struct Mute <: AbstractBinding end
R.is_input(::Mute) = true; R.claims(::Mute) = ()
mutable struct Dev <: AbstractDevice
    kind::Symbol; ch::Channel{Int}; released::Threads.Atomic{Int}; unblocked::Int; inits::Int
end
Dev(k) = Dev(k, Channel{Int}(1), Threads.Atomic{Int}(0), 0, 0)
R.init!(d::Dev) = (d.inits += 1; d.kind === :badinit && error("no hardware"); nothing)
R.shutdown!(d::Dev) = (Threads.atomic_add!(d.released, 1); nothing)
R.unblock!(d::Dev) = (d.unblocked += 1; d.kind === :badunblock && error("hook"); close(d.ch); nothing)
function R.loop(d::Dev, h)
    if d.kind === :blocked; try take!(d.ch) catch end
    else while running(h); wait_next_snapshot(h); end end
    nothing
end
struct Boom <: R.AbstractComponent; at::Float64; end
R.x_init(::Boom) = (q = 0.0,); R.y_types(::Boom) = (q = Float64,); R.y_state(::Boom, (; x)) = (q = x.q,)
R.x_deriv(c::Boom, (; t)) = t > c.at ? error("boom") : (q = 1.0,)
const SCEN = Symbol(ARGS[2]); const n_trials = Ref(0)
const PAIRS = length(ARGS) > 2
const kinds = SCEN in (:devices, :devfail) ? [:plain, :blocked, :plain2] :
              SCEN === :badhooks ? [:badinit, :badunblock, :blocked] : Symbol[]
const boom = SCEN in (:devfail, :fail, :stepfail) ? 0.15 : Inf
advance(sim) = SCEN in (:step, :stepfail) ? step!(sim; frames = 2) : SCEN === :stepend ? step!(sim; frames = 5, t_end = 0.2) :
               run!(sim; t_end = 0.2)
const tally = Dict{Any,Vector{String}}()
note(k) = (push!(get!(() -> String[], tally, k), join(HITS, " + "));
           PAIRS && (println(OUT, k, "\t", join(HITS, " + ")); flush(OUT)))
const OUT = PAIRS ? open(ARGS[3], "a") : stdout
function trial(targets)
    sim = Simulation(R.Group((c = Boom(boom),)); Δt_frame = 1//10, join_timeout = 2.0)
    devs = Dev.(kinds); foreach(d -> attach!(sim, d, Mute()), devs)
    init!(sim)
    empty!(HITS); copy!(TARGETS, targets); COUNT[] = 0
    n_trials[] += 1; n_trials[] % 200 == 0 && GC.gc()
    GC.enable(false)
    t0 = time(); ticks = 0
    out = try
        CALLER[] = current_task()
        Base.sigatomic_end()
        advance(sim); :returned
    catch err
        nameof(typeof(err))
    end
    ticks = COUNT[]; empty!(TARGETS)
    while pending(); try Base.sigatomic_end() catch end; end
    GC.enable(true); slow = time() - t0 > 1.5
    lc, rec = lifecycle(sim), termination(sim)
    src = rec === nothing ? :none : rec.source isa LoopError ? (:LoopError, nameof(typeof(rec.source.exception))) : string(rec.source)
    names = rec === nothing ? String[] : [x.who for r in rec.residue for x in r.recent if x isa DeviceJoinTimeout]
    note((:outcome, out, lc, src, isempty(names) ? "" : "named"))
    lc === :running && note(:BAD_running)
    lc in (:stopped, :errored) && rec === nothing && note(:BAD_norecord)
    slow && note(:BAD_slow)
    allunique(names) || note(:BAD_named_twice)
    boom < 1 && sim.run.frame == 2 && !(rec !== nothing && rec.source isa LoopError) && note(:BAD_failure_lost)
    sim.control.paused && note(:BAD_paused)
    for (i, d) in enumerate(devs)
        d.inits > 0 || continue
        named = any(startswith("device $i "), names)
        freed = timedwait(() -> d.released[] > 0, named ? 0.001 : 0.5; pollint = 0.001) === :ok
        freed || named || note((:BAD_leaked_unnamed, d.kind))
        d.unblocked == 0 && d.kind !== :badinit && note((:unblock_skipped, named ? "named" : "unnamed"))
        d.released[] > 1 && note(:released_twice)
        close(d.ch)
    end
    # named or not, a device whose blocking call has returned leaves by itself
    timedwait(() -> all(d -> d.inits == 0 || d.released[] > 0, devs), 0.5; pollint = 0.001) === :ok || note(:BAD_stuck)
    ticks
end
function main()
    load_instrumented(ARGS[1])
    Base.sigatomic_begin()
    with_logger(NullLogger()) do
        Base.invokelatest(trial, Int[]); K = Base.invokelatest(trial, Int[]); empty!(tally)
        PAIRS || for k in 1:K; Base.invokelatest(trial, [k]); end
        if PAIRS
            from = parse(Int, ARGS[4])           # the pairs counted in one run of numbers
            for n in from:K*40-1
                println(OUT, "@", n); flush(OUT)
                Base.invokelatest(trial, [n ÷ 40 + 1, n ÷ 40 + 2 + n % 40])
            end
            println(OUT, "@done"); flush(OUT)
        end
        println("== $SCEN $(PAIRS ? "pairs" : "singles"), $K ticks")
    end
    for k in sort(collect(keys(tally)); by = string)
        w = tally[k]
        println(rpad(length(w), 6), k, startswith(string(k), "(:outcome, :returned, :stopped") ? "" : "   e.g. " * join(unique(w)[1:min(end, 6)], ", "))
    end
end
main()
