# Trial probe (roadmap_test_suite.md, R16): what a user reads on a pure function
# shaped like a stage, which allocates for its result alone. Default flags, as
# at a user's REPL. Run from the worktree:
#
#   julia --startup-file=no --project=test ../allocation_trial_probes/stage_result.jl
using BenchmarkTools, StaticArrays
mutable struct Cell; v::Float64; end
vector_out(x) = [x, 2x]                    # a Vector where an SVector was meant
named_out(x) = (; y = [x, 2x])             # the same inside a stage's NamedTuple
ref_out(x) = Ref(x)
cell_out(x) = Cell(x)
matrix_out(x) = [x 2x; 3x 4x]
static_out(x) = SVector(x, 2x)             # clean

println("global scope, as typed at the REPL")
for f in (vector_out, named_out, ref_out, cell_out, matrix_out, static_out)
    f(1.0)
end
println("  @allocated vector_out(1.0)  = ", @allocated vector_out(1.0))
println("  @allocated named_out(1.0)   = ", @allocated named_out(1.0))
println("  @allocated ref_out(1.0)     = ", @allocated ref_out(1.0))
println("  @allocated cell_out(1.0)    = ", @allocated cell_out(1.0))
println("  @allocated matrix_out(1.0)  = ", @allocated matrix_out(1.0))
println("  @allocated static_out(1.0)  = ", @allocated static_out(1.0))
x = 1.0
println("  @allocated vector_out(x), x a global = ", @allocated vector_out(x))
println("  y = @allocated(vector_out(1.0)) then @allocations = ", @allocations vector_out(1.0))

function inside()
    println("inside a function")
    for f in (vector_out, named_out, ref_out, cell_out, matrix_out, static_out)
        println("  ", rpad(f, 12), " @allocated ", lpad(@allocated(f(1.0)), 4), "   @ballocated ",
                lpad(@ballocated($f(1.0)), 4), "   @ballocated one sample ",
                lpad(@ballocated($f(1.0), samples = 1, evals = 1), 4))
    end
end
inside()
