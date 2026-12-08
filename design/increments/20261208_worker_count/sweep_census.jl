# Which of the `Dual` sweep's fixtures are assemblies: a census by the sweep's
# own walk. Run from the worktree's root under the gate's flags.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using .RedstoneTests: Redstone
suite = RedstoneTests
kids(comp) = Redstone.children("", comp)
depth(comp) = (k = try kids(comp) catch; [] end; isempty(k) ? 0 : 1 + maximum(depth(last(p)) for p in k))
leaves(comp) = (k = try kids(comp) catch; [] end; isempty(k) ? 1 : sum(leaves(last(p)) for p in k))
rows = []
for name in sort(names(suite; all = true))
    isdefined(suite, name) || continue
    T = getfield(suite, name)
    T isa DataType && isconcretetype(T) && T <: Redstone.AbstractComponent &&
        parentmodule(T) === suite && nameof(T) === name || continue
    comp = try T() catch err; err isa MethodError || rethrow(); continue end
    name === :InterruptInside && continue
    nominal = try Redstone.build(comp); true catch; false end
    push!(rows, (; name, nominal, depth = depth(comp), leaves = leaves(comp)))
end
for nominal in (true, false)
    set = filter(r -> r.nominal == nominal, rows)
    println(nominal ? "covered" : "refused at nominal", ": ", length(set), ", assemblies ", count(r -> r.depth > 0, set),
            ", by depth ", [d => count(r -> r.depth == d, set) for d in sort(unique(r.depth for r in set))])
end
covered = filter(r -> r.nominal && r.depth > 0, rows)
println("covered assemblies, leaves each: ", sort([r.leaves for r in covered]))
println(join(("$(r.name) d$(r.depth) n$(r.leaves)" for r in covered), ", "))
