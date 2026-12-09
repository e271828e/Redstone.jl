# The sweep's loop, every fixture's outcome at `ProbeDual` recorded rather than
# asserted, so a mutant's catches can be named fixture by fixture.
# Run from the worktree's root under the gate's flags:
#   julia ... --project=test ../dual_sweep_probes/sweep_probe.jl OUT.tsv
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using .RedstoneTests: Redstone
using Test
const R = Redstone
suite = RedstoneTests
const PINNED = (:OffsetAtLiteral, :PinnedGetsDual, :PinnedState, :TypedGain)
describe(err) = err isa R.DiagnosticError ?
    join((string(nameof(typeof(d))) for d in RedstoneTests.carried_diagnostics(err)), ",") :
    "THROW:" * string(nameof(typeof(err)))
open(ARGS[1], "w") do io
    Test.collect_test_logs() do
        for name in sort(names(suite; all = true))
            isdefined(suite, name) || continue
            T = getfield(suite, name)
            T isa DataType && isconcretetype(T) && T <: R.AbstractComponent &&
                parentmodule(T) === suite && nameof(T) === name || continue
            comp = try T() catch err; err isa MethodError || rethrow(); continue end
            name === :InterruptInside && continue
            nominal = try R.build(comp); "ok" catch err; describe(err) end
            nominal == "ok" || (println(io, name, "\tnominal-refused\t", nominal); continue)
            dual = try R.build(comp; activations = (Float64, R.ProbeDual)); "ok" catch err; describe(err) end
            expected = name in PINNED ? "refuse" : "ok"
            flag = (expected == "ok") == (dual == "ok") ? "as-expected" : "CHANGED"
            println(io, name, "\t", flag, "\t", dual)
        end
    end
end
println("wrote ", ARGS[1])
