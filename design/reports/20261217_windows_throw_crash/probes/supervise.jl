# Runs children, reports each one's raw exit code, and keeps its log.
# Usage: supervise.jl lifecycle <cold|warm> <minutes>  |  supervise.jl probes <seconds>
const HERE = @__DIR__
const LOGS = mkpath(joinpath(HERE, "logs"))
const FLAGS = `--startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes`
const JULIA = joinpath(Sys.BINDIR, Base.julia_exename())
code(p) = p.termsignal != 0 ? "signal $(p.termsignal)" : "0x" * string(UInt32(p.exitcode & 0xffffffff); base = 16)

function child(name, cmd)
    log = joinpath(LOGS, "$name.log")
    t0 = time()
    p = open(io -> run(pipeline(ignorestatus(cmd); stdin = devnull, stdout = io, stderr = io)), log, "w")
    lines = readlines(log)
    last_start = something(findlast(contains("Starting testset"), lines), 0)
    passes = count(startswith("=== pass"), lines)
    println("CHILD $name exit $(code(p)) after $(round(Int, time() - t0)) s, $passes passes, reports ",
            count(contains("EXCEPTION_ACCESS_VIOLATION"), lines), " | last started: ",
            last_start == 0 ? "-" : strip(lines[last_start]))
    if p.exitcode != 0 || p.termsignal != 0
        println("---- tail of $name"); foreach(println, last(lines, 25)); println("----")
    end
    flush(stdout)
    p.exitcode
end

if ARGS[1] == "lifecycle"
    mode, deadline = ARGS[2], time() + 60 * parse(Float64, ARGS[3])
    bad = Ref(0)
    @sync for slot in 1:4
        @async begin
            k = 0
            while time() < deadline
                k += 1
                cmd = addenv(`$JULIA -t 4,1 $FLAGS --project=$(joinpath(HERE, "..", "test")) $(joinpath(HERE, "lifecycle.jl")) $deadline`,
                             "JULIA_LOAD_PATH" => "@", "JULIA_TEST_VERBOSE" => "true",
                             "VEH_DLL" => mode == "handler" ? joinpath(HERE, "veh.dll") : "")
                t0 = time()
                child("lifecycle_$(mode)_$(slot)_$k", cmd) == 0 && continue
                bad[] += 1
                time() - t0 < 30 && break     # a broken setup, not the crash
            end
        end
    end
    for f in readdir(LOGS; join = true)
        foreach(l -> println("LOG ", basename(f), ": ", l), last(filter(contains(r"faults claimed|handler installed|=== done|=== red"), readlines(f)), 4))
    end
    println("SUMMARY lifecycle $mode: $(bad[]) children died or failed")
elseif ARGS[1] == "refusals"
    refusal(name, case, collect; dll = "") = child(name,
        addenv(`$JULIA -t 4,1 $FLAGS --project=$(joinpath(HERE, "..", "test")) $(joinpath(HERE, "refusals.jl")) $case $(ARGS[2]) $collect`,
               "JULIA_LOAD_PATH" => "@", "VEH_DLL" => dll))
    for case in ("init", "run", "overlay", "step")
        refusal("$(case)_natural", case, "no")
        refusal("$(case)_collect", case, "yes")
        refusal("$(case)_handler", case, "yes"; dll = joinpath(HERE, "veh.dll"))
    end
    for f in readdir(LOGS; join = true)
        foreach(l -> println("LOG ", basename(f), ": ", l), last(filter(contains(r"refusals,|claimed|installed"), readlines(f)), 3))
    end
elseif ARGS[1] == "mechanism"
    run(ignorestatus(`$JULIA --startup-file=no $(joinpath(HERE, "unwind.jl"))`))
    child("control_sigint", `$JULIA -t 4,1 --startup-file=no $(joinpath(HERE, "probe.jl")) control_sigint 0`)
    probe(name, case, seconds; env...) = child(name, addenv(`$JULIA -t 4,1 --startup-file=no $(joinpath(HERE, "probe.jl")) $case $seconds`, (string(k) => v for (k, v) in env)...))
    dll = joinpath(HERE, "veh.dll")
    for round in 1:3, gc in ("gc", "alloc")
        probe("grow_stack_$(gc)_$round", "grow_stack+$gc", ARGS[2])          # throw last: expected to die
        probe("grow_inside_$(gc)_$round", "grow_inside+$gc", ARGS[2])        # code after the throw
        probe("grow_stack_veh_$(gc)_$round", "grow_stack+$gc", ARGS[2]; VEH_DLL = dll)
    end
    probe("control_sigint_veh", "control_sigint", 0; VEH_DLL = dll)
    for f in readdir(LOGS; join = true)
        foreach(l -> println("LOG ", basename(f), ": ", l), last(filter(contains(r"rounds|claimed|installed"), readlines(f)), 3))
    end
else
    for name in ("control_sigint", "control_badread")
        child(name, `$JULIA -t 4,1 --startup-file=no $(joinpath(HERE, "probe.jl")) $name 0`)
    end
    for body in ("no_throw", "same_task", "fresh_task", "grow_stack", "failed_task"), gc in ("gc", "alloc")
        child("$(body)_$gc", `$JULIA -t 4,1 --startup-file=no $(joinpath(HERE, "probe.jl")) $body+$gc $(ARGS[2])`)
    end
end
