# Mutant runner, after the previous increment's p07_mutants.jl: loads the suite
# once, then for each mutant re-evaluates the one top-level definition it edits
# inside `Redstone`, runs the named test functions, records red or green, and
# re-evaluates the original. Never writes a file.
const WT = joinpath(@__DIR__, "..", "probe_value_x1")
cd(WT)
include(joinpath(WT, "test", "RedstoneTests.jl"))
using Test, Redstone

function span(text, needle)
    at = findfirst(needle, text)
    at === nothing && error("needle not found: $needle")
    pos = 1
    while pos <= ncodeunits(text)
        ex, next = Meta.parse(text, pos; greedy = true, raise = true)
        ex === nothing && break
        if first(at) >= pos && last(at) < next
            return pos, next - 1
        end
        pos = next
    end
    error("no span")
end

evalspan(src) = Core.eval(Redstone, Meta.parseall(src))

function run_mutant(name, file, old, new, tests)
    text = read(joinpath(WT, file), String)
    count(old, text) == 1 || error("$name: old text occurs $(count(old, text)) times")
    lo, hi = span(text, old)
    original = text[lo:hi]
    evalspan(replace(original, old => new))
    red = false
    detail = ""
    try
        @testset "$name" begin
            for t in tests
                Base.invokelatest(getfield(RedstoneTests, t))
            end
        end
    catch err
        red = true
        detail = err isa Test.TestSetException ? "fail=$(err.fail) error=$(err.error)" : string(typeof(err))
    finally
        evalspan(original)
    end
    println("MUTANT ", rpad(name, 46), red ? "RED   " : "GREEN ", detail)
    flush(stdout)
end

include(ARGS[1])   # the mutant list: calls to run_mutant
