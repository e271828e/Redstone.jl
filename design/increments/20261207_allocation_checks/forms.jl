# Trial probe (roadmap_test_suite.md, R16): what each form of an allocation
# check reads on bodies whose allocation is known. Run from the worktree:
#
#   JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes \
#       --project=test ../allocation_trial_probes/forms.jl
#
# Every measurement sits inside a function, as the suite's do.
using BenchmarkTools

const SINK = Ref{Any}()
const NOISE = Ref{Any}()

struct Clean end                                   # a body that allocates nothing
(::Clean)() = nothing
(::Clean)(k) = nothing

struct Every end                                   # allocates on every call, by a side effect
(::Every)() = (SINK[] = [1.0]; nothing)
(::Every)(k) = (SINK[] = [1.0, 2.0]; nothing)

fresh(x) = Ref(x)                                  # returns a fresh object and does nothing else
dynamic(r) = (r[])(1.0)                            # a dynamic call that returns a boxed Float64
dynamic_unused(r) = ((r[])(1.0); nothing)          # the same, its result dropped inside
keyword(x; n = 0) = (n > 0 && (SINK[] = zeros(n)); nothing)

default_form(f::F, args::Vararg{Any,N}) where {F,N} = @ballocated $f($args...)
one_sample(f::F, args::Vararg{Any,N}) where {F,N} = @ballocated $f($args...) samples = 1 evals = 1
base_form(f::F, args::Vararg{Any,N}) where {F,N} = @allocated f(args...)

function row(label, f, args...)
    f(args...)                                     # the warm-up call
    println(rpad(label, 44), lpad(default_form(f, args...), 8), lpad(one_sample(f, args...), 8),
            lpad(base_form(f, args...), 8))
end

function simple_calls()
    println(rpad("body", 44), lpad("default", 8), lpad("one", 8), lpad("base", 8))
    for body in (Clean(), Every())                 # a local of no concrete type, as `bodies[name]` is
        row("$(nameof(typeof(body)))()", body)
        row("$(nameof(typeof(body)))(1)", body, 1)
    end
    row("fresh(1.0), result unused", fresh, 1.0)
    cell = Ref{Any}(x -> x + 1.0)
    row("dynamic(cell), boxed result returned", dynamic, cell)
    row("dynamic_unused(cell), result dropped", dynamic_unused, cell)
end

# The calls `@allocated` wraps in a closure: a keyword, a field read.
function wrapped_calls()
    println("\n", rpad("@allocated on a call it wraps in a closure", 60), lpad("bytes", 8))
    for x in (1, 2.0)                              # a loop variable, captured unboxed
        keyword(x; n = 0); keyword(x; n = 4)
        println(rpad("  keyword($x; n = 0), clean", 60), lpad(@allocated(keyword(x; n = 0)), 8))
        println(rpad("  keyword($x; n = 4), allocates", 60), lpad(@allocated(keyword(x; n = 4)), 8))
    end
    y = 1
    y = 2.0                                        # reassigned, so the closure captures a `Core.Box`
    keyword(y; n = 0)
    println(rpad("  keyword(y; n = 0), clean, y reassigned before", 60), lpad(@allocated(keyword(y; n = 0)), 8))
    holder = (; inner = (; value = 3.0))
    keyword(holder.inner.value)
    println(rpad("  keyword(holder.inner.value), clean, a field read", 60),
            lpad(@allocated(keyword(holder.inner.value)), 8))
    println(rpad("  fresh(holder.inner.value), result unused", 60), lpad(@allocated(fresh(holder.inner.value)), 8))
end

# A clean body read while a task on another thread allocates.
function foreign_thread(n)
    println("\nthreads: ", Threads.nthreads(), " default, ", Threads.nthreads(:interactive), " interactive")
    body = Clean()
    body()
    count_reds(form) = count(_ -> form(body) != 0, 1:n)
    println(rpad("quiet process, reds in $n reads", 44), lpad(count_reds(one_sample), 8), lpad(count_reds(base_form), 8))
    stop = Threads.Atomic{Bool}(false)
    noise = Threads.@spawn begin
        total = 0
        while !stop[]
            NOISE[] = zeros(16)                    # escapes, so the compiler keeps it
            total += 1
        end
        total
    end
    reds = (count_reds(one_sample), count_reds(base_form))
    stop[] = true
    println(rpad("  the noise task's allocations meanwhile", 44), lpad(fetch(noise), 12))
    println(rpad("another thread allocating, reds in $n reads", 44), lpad(reds[1], 8), lpad(reds[2], 8))
    println(rpad("default form meanwhile", 44), lpad("-", 8), lpad("-", 8))
    stop[] = false
    noise = Threads.@spawn begin
        total = 0
        while !stop[]
            NOISE[] = zeros(16)                    # escapes, so the compiler keeps it
            total += 1
        end
        total
    end
    bytes = default_form(body)
    stop[] = true
    wait(noise)
    println(rpad("  default form's read under the same noise", 44), lpad(bytes, 8))
end

if get(ENV, "PROBE_PART", "all") == "all"
    simple_calls()
    wrapped_calls()
end
foreign_thread(2000)
