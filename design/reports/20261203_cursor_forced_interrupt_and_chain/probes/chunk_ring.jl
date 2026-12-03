# The chain's four chunks alone, outside the frame: a loop calls them in turn.
# "ring" rewires the first gain to read the last gain's cell, so the whole run
# is one dependency chain and the time per link is its latency. "open" leaves
# the first gain on the plant's cell, which nothing in the loop writes.
#     julia --startup-file=no -t 1 chunk_ring.jl v0 vA v5 C ...
using StaticArrays, Printf, Statistics
include(joinpath(@__DIR__, "ab_fixtures.jl"))
const extra = quote
    function walk3!(c1, c2, c3, n)
        for _ in 1:n
            c1(); c2(); c3()
        end
    end
    function chunks(ring::Bool)
        model = chain_model(64, "gain")
        cs = model.exec.bodies.sweep_2.interior
        # the first chunk holds the plant's entry and 15 gains; the gains' walk is chunks 2 to 5 less the tail
        gains = [(c, i) for c in cs for i in 1:length(c.entries) if typeof(c.entries[i]).parameters[2] === Gain]
        if ring   # chunk 2's first gain reads chunk 4's last gain
            e, last = cs[2].entries[1], cs[4].entries[16]
            T = typeof(e)
            k = findfirst(==(:inputs), fieldnames(T))
            rewired = T(ntuple(f -> f == k ? (e = last.outputs.out,) : getfield(e, f), fieldcount(T))...)
            cs[2].entries = Base.setindex(cs[2].entries, rewired, 1)
        end
        (model, cs, length(gains))
    end
    function sample_chunks(cs, n, samples)
        c1, c2, c3 = cs[2], cs[3], cs[4]   # three all-gain chunks: 48 links
        best = typemax(UInt64)
        for _ in 1:samples
            t0 = time_ns()
            walk3!(c1, c2, c3, n)
            best = min(best, time_ns() - t0)
        end
        best / (48n)
    end
end
function load(name)
    w = load_variant(name)
    Core.eval(w, extra)
    w
end
function main(names, wrappers)
    cases = [(name, w, ring, w.chunks(ring)) for (name, w) in zip(names, wrappers) for ring in (true, false)]
    for (name, w, ring, (model, cs, ngains)) in cases
        println("SETUP ", name, ring ? " ring" : " open", " chunks ", [length(c.entries) for c in cs], " gains ", ngains)
        w.sample_chunks(cs, 1000, 5)
    end
    times = zeros(6, length(cases))
    for r in 1:6, i in (isodd(r) ? eachindex(cases) : reverse(eachindex(cases)))
        name, w, ring, (model, cs, _) = cases[i]
        times[r, i] = w.sample_chunks(cs, 5000, 200)
    end
    for (i, (name, _, ring, _)) in enumerate(cases)
        @printf("CASE %-6s %s  least %6.3f  median %6.3f ns/link  rounds %s\n", name, ring ? "ring" : "open",
                minimum(times[:, i]), median(times[:, i]), join(round.(times[:, i]; digits = 2), " "))
    end
end
const WRAPPERS = [load(name) for name in ARGS]
Base.invokelatest(main, ARGS, WRAPPERS)
