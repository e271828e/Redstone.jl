# P06: the compile pins of test_readers.jl:333 and test_log.jl:369, run alone,
# twice in one process, and in the other order.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using Test
function tally(f, tag)
    ts = @testset Test.DefaultTestSet "$tag" begin
        f()
    end
    c = Test.get_test_counts(ts)
    println("== $tag: pass=$(c.passes + c.cumulative_passes) fail=$(c.fails + c.cumulative_fails) error=$(c.errors + c.cumulative_errors)")
end
order = get(ENV, "P06_ORDER", "readers,log")
for n in split(order, ",")
    f = getfield(RedstoneTests, Symbol("test_", n))
    try tally(f, "$n first") catch err; println("== $n first threw ", typeof(err)) end
end
for n in split(order, ",")
    f = getfield(RedstoneTests, Symbol("test_", n))
    try tally(f, "$n second") catch err; println("== $n second threw ", typeof(err)) end
end
