inv = ccall(:jl_debug_method_invalidation, Any, (Cint,), 1)
@eval using Redstone
ccall(:jl_debug_method_invalidation, Any, (Cint,), 0)
# entries: MethodInstance/CodeInstance, depth ..., ending in the triggering Method and its tag
hits = Set{String}(); group = Any[]
name(x) = x isa Core.CodeInstance ? sprint(show, x.def) : sprint(show, x)
for x in inv
    push!(group, x)
    if x isa Method || (x isa String && startswith(x, "jl_method_table"))
        m = something(findlast(g -> g isa Method, group), 0)
        if m > 0 && any(g -> occursin(r"temp_cleanup_atexit|start_profile_listener|temp_cleanup_purge", name(g)), group)
            push!(hits, sprint(show, group[m]))
        end
        x isa String && empty!(group)
    end
end
println(length(inv), " log entries"); foreach(h -> println("  trigger: ", first(h, 200)), hits)
ms = unique(x for x in inv if x isa Method && x.module === Redstone)
println("Redstone methods that invalidate anything: "); foreach(m -> println("  ", first(sprint(show, m), 170)), ms)
