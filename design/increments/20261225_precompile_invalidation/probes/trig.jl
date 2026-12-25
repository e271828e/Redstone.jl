# The methods whose insertion discards Redstone instances, with how many each takes
using Redstone
const LOG = ccall(:jl_debug_method_invalidation, Any, (Cint,), 1)
@eval using $(Symbol(ARGS[1]))
ccall(:jl_debug_method_invalidation, Any, (Cint,), 0)
isred(x) = (mi = x isa Core.CodeInstance ? x.def : x; mi isa Core.MethodInstance && mi.def isa Method && startswith(string(parentmodule(mi.def)), "Redstone"))
let n = 0
    for x in LOG
        isred(x) && (n += 1)
        if x isa Method; n > 0 && println(n, "  ", first(string(x), 230)); n = 0; end
    end
end
