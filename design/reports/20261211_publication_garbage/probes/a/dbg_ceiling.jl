using Redstone
import Redstone: Pacer, close_gate!, open_gate!, _collect_ceiling, COLLECT_AT
const GARBAGE = Ref{Any}(nothing)
function t()
    pacer = Pacer(:gate); pacer.pace = 1.0
    GC.enable(false)
    for _ in 1:ceil(Int, _collect_ceiling() / 4_000_000) + 1
        GARBAGE[] = zeros(UInt8, 4_000_000)
    end
    GARBAGE[] = nothing
    g = Base.gc_num(); println("pending ", g.allocd + g.deferred_alloc, " ceiling ", _collect_ceiling())
    close_gate!(pacer); held = (pacer.forced, pacer.gated); open_gate!(pacer)
    GC.enable(true); close_gate!(pacer)
    g = Base.gc_num()
    ran = (pacer.forced, pacer.gated, g.allocd < COLLECT_AT); open_gate!(pacer)
    println(held, ran, " allocd after ", g.allocd, " deferred ", g.deferred_alloc)
end
t(); t()
