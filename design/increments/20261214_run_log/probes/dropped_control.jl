include("dropped_defs.jl")
foot() = (s = read(`footprint -p $(getpid())`, String); m = match(r"Footprint:\s*([\d.]+ \w+)", s); m === nothing ? "?" : m[1])
const COLLECT = "collect" in ARGS
one(10); GC.gc(); print("start ", foot())
for k in 1:8
    t = COLLECT ? (@elapsed GC.gc()) : 0.0
    one(5000); print(" | ", foot(), COLLECT ? " ($(round(1000t; digits=1)) ms)" : "")
end
println()
