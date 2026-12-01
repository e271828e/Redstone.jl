# Mutant driver: loads the suite once from the review worktree, then for each mutant
# evaluates a mutated copy of a source block into `Redstone`, runs the chosen test
# functions, and restores the original block.
#   cd ../classifier_selector_review && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no \
#       --project=test ../classifier_selector_review_probes/mutants.jl [names...]
using Test
const W = pwd()
const P = joinpath(dirname(W), "classifier_selector_review_probes")
include(joinpath(W, "test/RedstoneTests.jl"))
using .RedstoneTests
const R = RedstoneTests.Redstone

lines(file, a, b) = join(readlines(joinpath(W, file))[a:b], "\n")
# The blocks a mutant may touch, by line range in the worktree's file at c2fefa78.
const BLOCKS = Dict(
    :tracer => ("src/tracer.jl", 179, 479),
    :diag => ("src/diagnostics.jl", 1019, 1068),
)
evalblock(text) = Core.eval(R, Meta.parseall(text))

include(joinpath(P, get(ENV, "MUTANT_DEFS", "mutant_defs.jl")))   # MUTANTS::Vector of (name, block, [(old,new)...], tests)

# The two library testsets and the descriptor's cycle testset, copied verbatim into functions.
let lib = readlines(joinpath(W, "test/test_library.jl")), desc = readlines(joinpath(W, "test/test_descriptor.jl"))
    Core.eval(RedstoneTests, Meta.parseall("function review_libsub()\n" * join(lib[952:969], "\n") * "\n" *
                                           join(lib[1053:1067], "\n") * "\nend"))
    Core.eval(RedstoneTests, Meta.parseall("function review_descsub()\n" * join(desc[446:506], "\n") * "\nend"))
end
const TESTS = Dict(
    :libsub => () -> RedstoneTests.review_libsub(),
    :descsub => () -> RedstoneTests.review_descsub(),
    :cycles => () -> RedstoneTests.build_algebraic_cycles(),
    :diag => () -> RedstoneTests.diagnostics_kind_set(),
    :library => () -> RedstoneTests.test_library(),
    :descriptor => () -> RedstoneTests.test_descriptor(),
    :extra => () -> Base.invokelatest(Main.extra_tests),
)
get(ENV, "MUTANT_EXTRA", "1") == "1" && isfile(joinpath(P, "extra_tests.jl")) && include(joinpath(P, "extra_tests.jl"))

function runset(tests)
    try
        @testset "mutant" begin
            for t in tests
                Base.invokelatest(TESTS[t])
            end
        end
        return (0, 0)
    catch e
        e isa Test.TestSetException ? (e.fail, e.error) : (-1, -1)
    end
end

selected = isempty(ARGS) ? MUTANTS : filter(m -> string(m[1]) in ARGS, MUTANTS)
for (name, block, edits, tests) in selected
    file, a, b = BLOCKS[block]
    original = lines(file, a, b)
    text = original
    ok = true
    for (old, new) in edits
        n = length(findall(old, text))
        n == 1 || (println("$name: edit occurs $n times: $(repr(old))"); ok = false)
        text = replace(text, old => new)
    end
    ok || continue
    evalblock(text)
    t0 = time()
    log = joinpath(P, get(ENV, "MUTANT_LOGS", "mutant_logs"), "$name.log")
    mkpath(dirname(log))
    result = open(log, "w") do io
        redirect_stdout(io) do
            redirect_stderr(io) do
                Base.invokelatest(runset, tests)
            end
        end
    end
    evalblock(original)
    println("$name: fail=$(result[1]) error=$(result[2]) tests=$(tests) $(round(time() - t0; digits = 1)) s")
    flush(stdout)
end
