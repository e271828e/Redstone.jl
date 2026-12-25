# Counts the Redstone functions a package's load discards, then times what the workload compiles after it.
using Redstone
const LOG = ccall(:jl_debug_method_invalidation, Any, (Cint,), 1)
@eval using $(Symbol(ARGS[1]))
ccall(:jl_debug_method_invalidation, Any, (Cint,), 0)
isred(mi) = mi isa Core.MethodInstance && mi.def isa Method && startswith(string(parentmodule(mi.def)), "Redstone")
wh(mi) = string(basename(string(mi.def.file)), ":", mi.def.line, " ", mi.def.name)
function main()
    owner = Dict{Int,Any}(); via = Dict{String,Set{Any}}(); seen = Set()
    for i in 1:length(LOG)-1
        mi = LOG[i] isa Core.CodeInstance ? LOG[i].def : LOG[i]
        (mi isa Core.MethodInstance && LOG[i+1] isa Integer) || (LOG[i] isa Method && empty!(owner); continue)
        k = Int(LOG[i+1]); filter!(p -> p.first < k, owner)
        isred(mi) || continue
        isempty(owner) && (owner[k] = mi)
        push!(seen, mi); push!(get!(via, wh(owner[minimum(keys(owner))]), Set()), mi)
    end
    seen, via
end
seen, via = main()
Base.cumulative_compile_timing(true); c0 = Base.cumulative_compile_time_ns()[1]
Redstone.workload()
ms = round(Int, (Base.cumulative_compile_time_ns()[1] - c0) / 1e6)
println("## ", ARGS[1], ": ", length(seen), " lost, ", ms, " ms")
for (o, s) in sort!(collect(via); by = p -> -length(p.second)); println("   ", length(s), " via ", o); end
