# Plain Julia, no Redstone. Usage: julia -t 4,1 probe.jl <case> <seconds>
Sys.iswindows() && ccall((:SetErrorMode, "kernel32"), stdcall, UInt32, (UInt32,), 0)
struct Boom <: Exception end
const CASE, SECONDS = ARGS[1], parse(Float64, ARGS[2])
const STOP = Threads.Atomic{Bool}(false)
const COUNT = Threads.Atomic{Int}(0)
const SINK = Ref{Any}()

@noinline deep(n) = n == 0 ? throw(Boom()) : (deep(n - 1); nothing)
@noinline nested(n) = n == 0 ? throw(Boom()) : try nested(n - 1) catch; throw(Boom()) end
@noinline tail() = throw(Boom())
@noinline mid(x) = (x > 0 && throw(Boom()); SINK[] = x; x + 1)
# `nested` again, but the compiler is not told that the call never returns, so
# code follows it and the return address lies inside the function.
@noinline nested_inside(n) = n == 0 ? (ccall(:jl_throw, Cvoid, (Any,), Boom()); 0) :
    try nested_inside(n - 1) catch; ccall(:jl_throw, Cvoid, (Any,), Boom()); SINK[] = n; n end
caught(f) = try f(); false catch err err isa Boom end

collector() = while !STOP[]; GC.gc(false); end
allocator() = while !STOP[]; SINK[] = [zeros(8) for _ in 1:100]; end

# Throws on one long-lived task: its exception stack is grown once.
same_task() = while !STOP[]; caught(() -> deep(5)); Threads.atomic_add!(COUNT, 1); GC.safepoint(); end
# Throws on a fresh task each time, so each throw allocates an exception stack.
fresh_task() = while !STOP[]; wait(Threads.@spawn caught(() -> deep(5))); Threads.atomic_add!(COUNT, 1); end
# A throw inside a catch, so the exception stack keeps growing.
grow_stack() = while !STOP[]; wait(Threads.@spawn caught(() -> nested(20))); Threads.atomic_add!(COUNT, 1); end
# Tasks that fail uncaught and end.
failed_task() = while !STOP[]; t = Threads.@spawn deep(5); try wait(t) catch end; Threads.atomic_add!(COUNT, 1); end
# The same churn with no throw at all.
no_throw() = while !STOP[]; wait(Threads.@spawn sum(zeros(8))); Threads.atomic_add!(COUNT, 1); end

# One throw per fresh task. In `tail` the throw ends the function, in `mid` it does not.
tail_throw() = while !STOP[]; wait(Threads.@spawn caught(tail)); Threads.atomic_add!(COUNT, 1); end
mid_throw() = while !STOP[]; wait(Threads.@spawn caught(() -> mid(1))); Threads.atomic_add!(COUNT, 1); end
tail_same_task() = while !STOP[]; caught(tail); Threads.atomic_add!(COUNT, 1); GC.safepoint(); end

grow_inside() = while !STOP[]; wait(Threads.@spawn caught(() -> nested_inside(20))); Threads.atomic_add!(COUNT, 1); end

const BODIES = Dict("grow_inside" => grow_inside, "tail_throw" => tail_throw, "mid_throw" => mid_throw, "tail_same_task" => tail_same_task, "same_task" => same_task, "fresh_task" => fresh_task, "grow_stack" => grow_stack,
                    "failed_task" => failed_task, "no_throw" => no_throw)

@noinline function send_then_throw()
    ccall(:raise, Cint, (Cint,), 2)
    throw(Boom())
end

const VEH = get(ENV, "VEH_DLL", "")
function install_handler()
    personality = cglobal((:__julia_personality, "libjulia-internal"))
    println("handler installed: ", ccall((:install, VEH), Cint, (Ptr{Cvoid},), personality))
end

function main()
    isempty(VEH) || install_handler()
    if CASE == "control_sigint"        # the October crash: silent, raw 0xC0000005
        Base.exit_on_sigint(false)
        caught(send_then_throw)
    elseif CASE == "control_badread"   # an ordinary bad read: a report, exit 1
        println(unsafe_load(Ptr{Int}(8)))
    else
        (body_name, gc_name) = split(CASE, "+")
        body, gc = BODIES[body_name], gc_name == "gc" ? collector : allocator
        tasks = [Threads.@spawn(body()) for _ in 1:3]
        push!(tasks, Threads.@spawn gc())
        t0 = time()
        while time() - t0 < SECONDS
            sleep(5)
            println("$(round(time() - t0)) s, $(COUNT[]) rounds, $(Base.gc_num().pause) collections"); flush(stdout)
        end
        STOP[] = true
        foreach(wait, tasks)
    end
    isempty(VEH) || println("safepoint faults claimed: ", ccall((:count, VEH), Clong, ()))
    println("=== done")
end
main()
