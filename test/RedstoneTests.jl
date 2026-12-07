module RedstoneTests

using Test, StaticArrays, LinearAlgebra, ForwardDiff, BenchmarkTools
using Redstone

include("imports.jl")

include("fixtures.jl")
include("utils.jl")

include("test_leaves.jl")
include("test_declare.jl")
include("test_assembly.jl")
include("test_store.jl")
include("test_build.jl")
include("test_library_junctions.jl")
include("test_library_sources.jl")
include("test_library_continuous.jl")
include("test_library_linear.jl")
include("test_library_discontinuities.jl")
include("test_library_discrete.jl")
include("test_library_controllers.jl")
include("test_library.jl")

include("test_executor.jl")
include("test_continuous.jl")
include("test_discrete.jl")
include("test_stepper.jl")
include("test_events.jl")
include("test_localization.jl")
include("test_lattices.jl")
include("test_adaptive.jl")

include("test_dataplane.jl")
include("test_roster.jl")
include("test_bindings.jl")
include("test_devices.jl")
include("test_log.jl")
include("test_trace.jl")
include("test_readers.jl")

include("test_conditions.jl")
include("test_trim.jl")
include("test_linearize.jl")

include("test_diagnostics.jl")
include("test_failures.jl")
include("test_lifecycle.jl")
include("test_show.jl")
include("test_descriptor.jl")
include("test_precompile.jl")

include("files.jl")

"""
Run one file's tests in a testset named `name` and print its summary as soon as
it completes. A nested testset stays silent until the root prints the whole
tree, so the summary is printed here by hand. The results still reach the
parent, so the final hierarchy is unchanged.
"""
function live(name, f)
    ts = @testset "$name" begin f() end
    Test.print_test_results(ts)
end

"""
The test function of the file `name`, `test_trace` for `"trace"`.
"""
function test_function(name::AbstractString)
    s = Symbol("test_", name)
    isdefined(@__MODULE__, s) || error("no tests named `$name` (`FILES` names them)")
    getfield(@__MODULE__, s)
end

"""
Run the whole suite in this process. Each file's summary prints as the file
completes. The root prints the total at the end, and expands only where
something failed. One file's tests are callable on their own: `test_trace()`.
`runtests.jl` runs the same files in parallel processes.
"""
function runall()
    @testset "Redstone" begin
        for name in FILES
            live(name, test_function(name))
        end
    end
end

"""
    runonly("trace", "devices")

Run only the named files' tests in this process, the loop of a live session.
A cold process costs about 55 s before the first file's tests run and little
per file after that, so name a generous set rather than the minimal one.
"""
function runonly(names::AbstractString...)
    functions = map(test_function, names)            # resolve first: a typo costs no run
    @testset "selected" begin
        for (n, f) in zip(names, functions)
            live(n, f)
        end
    end
end

"""
    run_file("trace", path)

Run one file's tests as a root testset, a worker's call from `runtests.jl`, and
return the counts and the time as plain data: `(; name, pass, fail, error,
broken, seconds)`. The output, the summary and any failure's report, goes to
the file at `path`, so that the driver prints each file's whole, never
interleaved with another worker's, even when the call throws.
"""
function run_file(name::AbstractString, path::AbstractString)
    f = test_function(name)
    started = time()
    counts = open(path, "w") do io
        redirect_stdio(stdout = io, stderr = io) do
            try
                ts = @testset "$name" begin f() end    # a root prints its own summary
                tc = Test.get_test_counts(ts)
                (pass = tc.passes + tc.cumulative_passes, fail = tc.fails + tc.cumulative_fails,
                 error = tc.errors + tc.cumulative_errors, broken = tc.broken + tc.cumulative_broken)
            catch err                                  # a root that did not pass throws its counts
                err isa TestSetException || rethrow()
                (pass = err.pass, fail = err.fail, error = err.error, broken = err.broken)
            end
        end
    end
    (; name, counts..., seconds = time() - started)
end

end # module RedstoneTests
