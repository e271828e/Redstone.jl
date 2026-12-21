# The order of a MethodInstance's CodeInstance chain after an invalidation, on this Julia.
g(x) = x + 1
f(x) = g(x) * 2
chain(mi) = (out = Any[]; ci = isdefined(mi, :cache) ? mi.cache : nothing;
             while ci !== nothing
                 push!(out, (min = Int(ci.min_world), max = ci.max_world == typemax(UInt) ? "∞" : Int(ci.max_world),
                             invoke = ci.invoke != C_NULL, owner = ci.owner))
                 ci = isdefined(ci, :next) ? ci.next : nothing
             end; out)
mi() = only(Base.specializations(only(methods(f))))
f(1); println("compiled:        ", chain(mi()), "  world ", Base.get_world_counter())
@eval g(x) = x + 2
println("after redefining: ", chain(mi()), "  world ", Base.get_world_counter())
f(1); println("after recall:     ", chain(mi()))
println("CodeInstance fields: ", fieldnames(Core.CodeInstance))
