# The cost of a two-entry harness `stage!`, run once against each tree: the
# unpatched source (scratch_base, c2fefa78) and the cure (the worktree). Each
# figure is the least of seven timings of 200 000 calls, and the bytes one call
# allocates, measured with its result used.
module Cost
include("probe_common.jl")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
staged(sim, n) = for k in 1:n; stage!(sim, "gain" => Float64(k), "count" => k); end
staged(sim, 10)
n = 200_000
per_call = minimum(@elapsed(staged(sim, n)) for _ in 1:7) / n
bytes = minimum(@allocated(stage!(sim, "gain" => 1.0, "count" => 2)) for _ in 1:5)
println(pathof(Redstone), ": ", round(per_call * 1e9), " ns per call, ", bytes, " bytes")
end
