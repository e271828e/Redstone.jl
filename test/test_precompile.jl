# --- the precompile workload (§9.7) ----------------------------------------------
# The claim is the image's, not a function's: a fresh process finds the
# workload in the package image, its generic compile already paid. The child
# is this process's `julia` under its flags and project, so it loads the
# image this run compiled, and it calls `workload` itself. The measure is the
# child's compile trace, the methods it still compiles, and never its compile
# time, which a loaded machine sets. The bound is wide: it tells an image
# that carries the workload from one that does not. The coverage flag is
# dropped, because an instrumented process ignores the image's native code
# and would measure the bare path.

function test_precompile()
    @testset "a cold process runs the workload off the package image (§9.7, D-289)" begin
        julia = filter(flag -> !startswith(flag, "--code-coverage"), Base.julia_cmd().exec)
        compiled = mktempdir() do dir
            trace_file = joinpath(dir, "trace.jl")
            child = `$julia --project=$(Base.active_project()) --trace-compile=$trace_file`
            run(`$child -e "using Redstone; Redstone.workload()"`)
            filter(contains("Redstone"), readlines(trace_file))
        end
        # An image leaves none, whichever flags its builder ran under. A bare
        # image leaves 873.
        @test length(compiled) ≤ 100
    end
end
