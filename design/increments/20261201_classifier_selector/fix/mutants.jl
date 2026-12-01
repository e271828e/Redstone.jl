# Mutant driver for the fix: loads the suite once from the fix worktree, then for each
# mutant evaluates a mutated copy of a source block into `Redstone`, runs the chosen test
# functions, and restores the original block. Blocks are found by markers, not lines.
#   cd ../classifier_selector_fix && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no \
#       --project=test ../classifier_selector_fix_probes/mutants.jl [names...]
using Test
const W = pwd()
const P = joinpath(dirname(W), "classifier_selector_fix_probes")
include(joinpath(W, "test/RedstoneTests.jl"))
using .RedstoneTests
const R = RedstoneTests.Redstone

function block(file, first_marker, last_marker)
    lines = readlines(joinpath(W, file))
    a = findfirst(l -> startswith(l, first_marker), lines)
    b = findfirst(l -> startswith(l, last_marker), lines) - 1
    join(lines[a:b], "\n")
end
const BLOCKS = Dict(
    :tracer => ("src/tracer.jl", "# --- the `Bool` and enum leaves", "\"Depth-first search"),
    :diag => ("src/diagnostics.jl", "# The cluster read out", "\"§8.3: one port written"),
)
evalblock(text) = Core.eval(R, Meta.parseall(text))

include(joinpath(P, "mutant_defs.jl"))   # MUTANTS::Vector of (name, block, [(old,new)...], tests)

const TESTS = Dict(
    :cycles => () -> RedstoneTests.build_algebraic_cycles(),
    :diag => () -> RedstoneTests.diagnostics_kind_set(),
)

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
for (name, blockname, edits, tests) in selected
    file, first_marker, last_marker = BLOCKS[blockname]
    original = block(file, first_marker, last_marker)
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
    log = joinpath(P, "mutant_logs", "$name.log")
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
