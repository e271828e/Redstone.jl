# For each method that discards Redstone code, the Base instances it hits first and the Redstone callers above them
using Redstone
const LOG = ccall(:jl_debug_method_invalidation, Any, (Cint,), 1)
@eval using $(Symbol(ARGS[1]))
ccall(:jl_debug_method_invalidation, Any, (Cint,), 0)
mi_of(x) = x isa Core.CodeInstance ? x.def : x
sig(mi) = try first(string(mi.specTypes), 200) catch; "(unprintable)" end
nm(mi) = string(parentmodule(mi.def), ".", mi.def.name, " ", sig(mi), " @", basename(string(mi.def.file)), ":", mi.def.line)
seen = Set{String}()
for i in 1:length(LOG)-1
    mi = mi_of(LOG[i]); (mi isa Core.MethodInstance && mi.def isa Method && LOG[i+1] isa Integer) || continue
    startswith(string(parentmodule(mi.def)), "Redstone") || continue
    # walk back to the shallower entries that lead here
    k = Int(LOG[i+1]); chain = [nm(mi)]; j = i - 1
    while j > 0 && k > 0
        m = mi_of(LOG[j])
        if m isa Core.MethodInstance && j < length(LOG) && LOG[j+1] isa Integer && Int(LOG[j+1]) < k; k = Int(LOG[j+1]); push!(chain, m.def isa Method ? nm(m) : "?"); end
        LOG[j] isa Method && break
        j -= 1
    end
    any(c -> startswith(c, "Redstone"), chain[2:end]) && continue
    key = join(reverse(chain), "\n      <- "); key in seen || (push!(seen, key); println(key, "\n"))
end
