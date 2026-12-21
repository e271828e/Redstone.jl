# How often a collection runs between reading LOG_MAPPED and mapped_after's
# GC.enable(false), when the call compiles mapped_after for a new closure type.
include(joinpath(@__DIR__, "prelude.jl"))
function mapped_after(f)
    GC.enable(false)
    try
        f()
        Redstone.LOG_MAPPED[]
    finally
        GC.enable(true)
    end
end
garbage = Any[]
const INSIDE = Ref(0)
hits, trials = 0, 200
for i in 1:trials
    for _ in 1:20_000; push!(garbage, rand(4)); end      # staging-like garbage between trials
    length(garbage) > 100_000 && empty!(garbage)
    closure = eval(:(() -> (INSIDE[] = Base.gc_num().pause; $i)))                       # a fresh type, so the call compiles
    before = Base.gc_num().pause
    Base.invokelatest(mapped_after, closure)
    INSIDE[] > before && (global hits += 1)
end
println("collections during the call between the read and the disable: ", hits, " of ", trials)
