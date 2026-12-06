using Redstone
import Redstone: AbstractComponent, local_wires, transparent_container, diagnostics, message, DiagnosticError, build
struct TickC <: AbstractComponent end
Redstone.x_init(::TickC) = nothing
Redstone.y_types(::TickC) = (y = Float64,)
Redstone.y_feedthrough(::TickC, _) = (y = 1.0,)
struct SlashT{U <: NamedTuple} <: AbstractComponent
    var"a/b"::U
end
local_wires(::SlashT) = ()
transparent_container(::SlashT) = Symbol("a/b")
err = try build(SlashT((left = TickC(), right = TickC()))); nothing catch e; e end
for d in diagnostics(err)
    println(typeof(d), " path=", repr(d.path), " site=", repr(d.site), " name=", repr(d.name),
            " declaration=", repr(d.declaration), " entry=", repr(d.entry), " position=", repr(d.position))
    println(message(d))
end
