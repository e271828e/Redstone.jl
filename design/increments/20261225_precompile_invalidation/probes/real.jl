# The discarded Redstone instances that a call at real types dispatches to, with the entry point that took each.
using Redstone
const LOG = ccall(:jl_debug_method_invalidation, Any, (Cint,), 1)
@eval using $(Symbol(ARGS[1]))
ccall(:jl_debug_method_invalidation, Any, (Cint,), 0)
isred(mi) = mi isa Core.MethodInstance && mi.def isa Method && startswith(string(parentmodule(mi.def)), "Redstone")
wh(mi) = string(basename(string(mi.def.file)), ":", mi.def.line, " ", mi.def.name)
function main()
    owner = Dict{Int,Any}(); out = Dict{Any,Set{String}}(); abstracts = 0; seen = Set()
    for i in 1:length(LOG)-1
        mi = LOG[i] isa Core.CodeInstance ? LOG[i].def : LOG[i]
        (mi isa Core.MethodInstance && LOG[i+1] isa Integer) || (LOG[i] isa Method && empty!(owner); continue)
        k = Int(LOG[i+1]); filter!(p -> p.first < k, owner)
        isred(mi) || continue
        isempty(owner) && (owner[k] = mi)
        e = owner[minimum(keys(owner))]
        mi in seen || (push!(seen, mi); Base.isdispatchtuple(mi.specTypes) || (abstracts += 1))
        Base.isdispatchtuple(mi.specTypes) && push!(get!(out, mi, Set{String}()), wh(e))
    end
    println("## ", ARGS[1], ": ", length(seen), " lost, ", length(out), " at real types")
    foreach(l -> println("   ", l), sort!([string(rpad(wh(mi), 44), " via ", join(es, ", ")) for (mi, es) in out]))
end
main()
