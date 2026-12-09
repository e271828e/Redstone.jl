# The suite's driver: runs the named files, or all of `FILES`, in worker
# processes and sums their counts into the suite's total. It never loads
# Redstone. Each worker loads `RedstoneTests` once and takes the next name from
# the queue as it frees up: all of `FILES`, the costliest first, or the named
# files in the order given. A worker runs under the driver's flags, threads and
# load path, so each file sees the layout it would see in one process. A file
# whose worker dies fails by name, and a fresh worker takes the rest of the queue.
using Distributed

include("files.jl")

# `addprocs` detaches the workers, so Ctrl-C reaches the driver alone; its exit
# kills a worker busy in a file, which would otherwise run on to the file's end.
const BUSY = Dict{Int,Base.Process}()
atexit(() -> foreach(proc -> kill(proc, Base.SIGKILL), values(BUSY)))

# `Base.julia_cmd()` carries the other gate flags; these two it drops.
function worker_flags()
    threads = "--threads=$(Threads.nthreads(:default)),$(Threads.nthreads(:interactive))"
    Base.JLOptions().warn_overwrite == 1 ? `$threads --warn-overwrite=yes` : `$threads`
end

# One worker per 3.5 GiB: a worker's resident memory peaks at 2.4 GiB with four.
function worker_count(n_files)
    n = get(ENV, "REDSTONE_TEST_WORKERS", nothing)
    n = n === nothing ? min(Sys.CPU_THREADS, floor(Int, Sys.total_memory() / (3.5 * 2^30))) : parse(Int, n)
    clamp(n, 1, n_files)
end

# `Distributed` would pin a worker's BLAS to one thread; the driver's layout stands.
function start_workers(n)
    pids = addprocs(n; exeflags = worker_flags(), enable_threaded_blas = true)
    @everywhere pids include($(joinpath(@__DIR__, "RedstoneTests.jl")))
    pids
end

# A worker that died or threw outside the tests fails its file by name. A dead
# worker's exit status tells a crash from an exit of its own, as on a lost
# link to the driver. The wait is bounded: the link can drop before the process ends.
function crashed(name, err, process, seconds)
    println("\n", name, ": the worker died or failed outside the tests")
    showerror(stdout, err)
    println()
    if err isa ProcessExitedException
        timedwait(() -> process_exited(process), 10.0)
        println("the worker's process: ", Base.process_status(process))
    end
    (; name, pass = 0, fail = 0, error = 1, broken = 0, seconds)
end

counted(n, noun) = n == 1 ? "1 $noun" : "$n $(noun)s"

function main(names)
    unknown = filter(∉(FILES), names)
    isempty(unknown) || error("no tests named $(join(repr.(unknown), ", ")) (`test/files.jl` names them)")
    started = time()
    pids = start_workers(worker_count(length(names)))
    println("Running $(counted(length(names), "file")) on $(counted(length(pids), "worker")), ",
            "$(worker_flags()) each, after $(round(time() - started; digits = 1)) s of startup")
    queue = collect(names)
    results = []
    @sync for pid in pids
        @async while !isempty(queue)
            name = popfirst!(queue)
            file_started = time()
            path = tempname()
            process = Distributed.worker_from_id(pid).config.process
            BUSY[pid] = process
            result = try
                remotecall_eval(Main, pid, :(RedstoneTests.run_file($name, $path)))
            catch err
                err
            end
            delete!(BUSY, pid)
            isfile(path) && (print(read(path, String)); rm(path))
            result isa Exception && (result = crashed(name, result, process, time() - file_started))
            push!(results, result)
            # `Distributed` drops a dead worker from `workers()` before its call throws.
            pid ∉ workers() && !isempty(queue) && (pid = only(start_workers(1)))
        end
    end
    total(results, time() - started)
end

function total(results, seconds)
    sum_of(field) = sum(r -> getfield(r, field), results; init = 0)
    pass, fail, error, broken = sum_of(:pass), sum_of(:fail), sum_of(:error), sum_of(:broken)
    println("\nRedstone: $(pass + fail + error + broken) assertions, $pass passed, $fail failed, ",
            "$error errored, $broken broken, in $(counted(length(results), "file")) and ",
            "$(round(seconds; digits = 1)) s")
    slowest = first(sort(results; by = r -> -r.seconds), 5)
    println("Slowest, from its call to its result: ",
            join(("$(r.name) $(round(Int, r.seconds)) s" for r in slowest), ", "))
    failed = [r.name for r in results if r.fail + r.error > 0]
    isempty(failed) || println("Failed: ", join(failed, ", "))
    isempty(failed)
end

main(isempty(ARGS) ? collect(FILES) : ARGS) || exit(1)
