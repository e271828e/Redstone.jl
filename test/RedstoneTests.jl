module RedstoneTests

using Test, StaticArrays, LinearAlgebra, ForwardDiff
using Redstone

# A file first loads without the functions that hold a `@testset`, the slowest to
# load, and `test_function` loads them once the file is to run. A helper that
# another file's tests call therefore holds none.
holds_testset(ex) = ex isa Expr &&
    (ex.head === :macrocall && ex.args[1] === Symbol("@testset") || any(holds_testset, ex.args))
definitions(ex) = holds_testset(ex) ? nothing : ex
test_functions(ex) = holds_testset(ex) ? ex : nothing

include("imports.jl")

include("fixtures.jl")
include("utils.jl")

include(definitions, "test_leaves.jl")
include(definitions, "test_declare.jl")
include(definitions, "test_assembly.jl")
include(definitions, "test_table.jl")
include(definitions, "test_build.jl")
include(definitions, "test_library_junctions.jl")
include(definitions, "test_library_sources.jl")
include(definitions, "test_library_continuous.jl")
include(definitions, "test_library_linear.jl")
include(definitions, "test_library_discontinuities.jl")
include(definitions, "test_library_discrete.jl")
include(definitions, "test_library_controllers.jl")
include(definitions, "test_library.jl")

include(definitions, "test_executor.jl")
include(definitions, "test_continuous.jl")
include(definitions, "test_jacobian.jl")
include(definitions, "test_rosenbrock.jl")
include(definitions, "test_discrete.jl")
include(definitions, "test_stepper.jl")
include(definitions, "test_events.jl")
include(definitions, "test_localization.jl")
include(definitions, "test_lattices.jl")
include(definitions, "test_adaptive.jl")

include(definitions, "test_dataplane.jl")
include(definitions, "test_roster.jl")
include(definitions, "test_bindings.jl")
include(definitions, "test_devices.jl")
include(definitions, "test_log.jl")
include(definitions, "test_trace.jl")
include(definitions, "test_readers.jl")

include(definitions, "test_conditions.jl")
include(definitions, "test_trim.jl")
include(definitions, "test_linearize.jl")

include(definitions, "test_diagnostics.jl")
include(definitions, "test_failures.jl")
include(definitions, "test_lifecycle.jl")
include(definitions, "test_show.jl")
include(definitions, "test_descriptor.jl")
include(definitions, "test_precompile.jl")

include("files.jl")

"""
Run one file's tests in a testset named `name` and print its summary as soon as
it completes. A nested testset stays silent until the root prints the whole
tree, so the summary is printed here by hand. The results still reach the
parent, so the final hierarchy is unchanged.
"""
function live(name, f)
    ts = @testset "$name" begin invokelatest(f) end
    Test.print_test_results(ts)
end

const LOADED = Set{String}()     # the files whose test functions are loaded

"""
The test function of the file `name`, `test_trace` for `"trace"`, loaded at the
first call. The caller runs it through `invokelatest`.
"""
function test_function(name::AbstractString)
    name in FILES || error("no tests named `$name` (`FILES` names them)")
    if name ∉ LOADED
        include(test_functions, joinpath(@__DIR__, "test_$name.jl"))
        push!(LOADED, name)
    end
    invokelatest(getglobal, @__MODULE__, Symbol("test_", name))
end

"""
Run the whole suite in this process. Each file's summary prints as the file
completes. The root prints the total at the end, and expands only where
something failed. `runtests.jl` runs the same files in parallel processes.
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
A name's test functions load at its first run and stay as loaded.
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
    started = time()
    f = test_function(name)
    counts = open(path, "w") do io
        redirect_stdio(stdout = io, stderr = io) do
            try
                ts = @testset "$name" begin invokelatest(f) end    # a root prints its own summary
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
