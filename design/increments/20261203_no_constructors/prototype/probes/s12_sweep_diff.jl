# Check 3: which fixture of the `Dual` sweep moves from covered to refused.
# The sweep's own classification at nominal, without the `ProbeDual` half.
# Run from a tree root with `julia --project=test s12_sweep_diff.jl <tree>`.
const TREE = ARGS[1]
include(joinpath(TREE, "test", "RedstoneTests.jl"))
using Test
import Redstone: AbstractComponent, DiagnosticError, build
suite = RedstoneTests
println("tree: ", TREE)
covered, skipped, refused = Symbol[], Symbol[], Pair{Symbol,String}[]
Test.collect_test_logs() do
    for name in sort(names(suite; all = true))
        isdefined(suite, name) || continue
        T = getfield(suite, name)
        T isa DataType && isconcretetype(T) && T <: AbstractComponent &&
            parentmodule(T) === suite && nameof(T) === name || continue
        comp = try
            T()
        catch err
            err isa MethodError || rethrow()
            push!(skipped, name)
            continue
        end
        try
            build(comp)
            push!(covered, name)
        catch err
            err isa InterruptException && name !== :InterruptInside && rethrow()
            what = err isa DiagnosticError ?
                   join((string(nameof(typeof(d)), hasproperty(d, :reason) ? " :$(d.reason)" : "")
                         for d in (err.carried isa Vector ? err.carried : [err.carried])), "; ") :
                   string(typeof(err))
            push!(refused, name => what)
        end
    end
end
println("counts: ", length(covered), " covered, ", length(skipped), " skipped, ",
        length(refused), " refused")
println("COVERED ", join(covered, " "))
for (name, what) in refused
    println("REFUSED ", name, " => ", what)
end
