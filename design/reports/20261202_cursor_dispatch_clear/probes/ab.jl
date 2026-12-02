# A/B harness: every variant's `src/` loads into its own wrapper module of one
# process, and the measurement interleaves them round by round, so machine
# state (frequency, thermal, other load) is common to all variants of a round.
#
#     julia --startup-file=no -t 1 --project=. bench/ab.jl v0 v1 ...
#
# Env: AB_N (gains, 64), AB_ROUNDS (8), AB_SAMPLES (200), AB_FRAMES (2000),
# AB_MODELS (1), AB_FIXTURE (gain | fan | poly | call). A variant named k times loads k times.
using StaticArrays, Printf, Statistics

const N = parse(Int, get(ENV, "AB_N", "64"))
const ROUNDS = parse(Int, get(ENV, "AB_ROUNDS", "8"))
const SAMPLES = parse(Int, get(ENV, "AB_SAMPLES", "200"))
const FRAMES = parse(Int, get(ENV, "AB_FRAMES", "2000"))
const MODELS = parse(Int, get(ENV, "AB_MODELS", "1"))
const FIXTURE = get(ENV, "AB_FIXTURE", "gain")

include(joinpath(@__DIR__, "ab_fixtures.jl"))

function main(names, wrappers)
    cases = [(name, wrapper, wrapper.chain_model(N, FIXTURE), Ref(0))
             for (name, wrapper) in zip(names, wrappers) for _ in 1:MODELS]
    for (_, wrapper, model, k) in cases           # compile and warm
        wrapper.sample!(model, k, FRAMES, 20)
    end
    times = zeros(ROUNDS, length(cases))
    for r in 1:ROUNDS
        order = circshift(collect(eachindex(cases)), r)
        isodd(r) || reverse!(order)
        for i in order
            _, wrapper, model, k = cases[i]
            times[r, i] = wrapper.sample!(model, k, FRAMES, SAMPLES)
        end
    end
    # One line per compiled instance: its least over the rounds and the median
    # of its per-round leasts. A name repeated on the command line loads again,
    # as its own module with its own compiled code, so each line is one sample
    # of where the compiler happened to place that variant.
    for (i, (name, _, _, _)) in enumerate(cases)
        @printf("CASE %-6s least %7.1f  median %7.1f  spread %5.1f\n", name,
                minimum(times[:, i]), median(times[:, i]),
                maximum(times[:, i]) - minimum(times[:, i]))
    end
end

const WRAPPERS = [load_variant(name) for name in ARGS]
Base.invokelatest(main, ARGS, WRAPPERS)
