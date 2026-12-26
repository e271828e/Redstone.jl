# What a take of the diagnostic cells costs, and what the cap keeps of a flood by the take's period.
# From the repo's root: julia -t 4 --project=test <this file>
using Redstone
import Redstone: DiagCell, EMPTY_DIAG, _take!, report_cell!, DiagBatch, StepFloor
const cells = [DiagCell(EMPTY_DIAG) for _ in 1:4]
f(cells, n) = (s = 0; for _ in 1:n, c in cells; s += _take!(c) === EMPTY_DIAG; end; s)
f(cells, 10); n = 10^7
println("quiet take: ", minimum(@elapsed(f(cells, n)) for _ in 1:5) / (4n) * 1e9, " ns per cell")
# a writer flooding from another task; the reader folds as fast as it can, then every 20 ms
function flood(period, T)
    cell = DiagCell(EMPTY_DIAG); stop = Threads.Atomic{Bool}(false); sent = Threads.Atomic{Int}(0)
    t = Threads.@spawn while !stop[]
        report_cell!(cell, StepFloor(0.0, 0.0, 0.0, 1, :rejected)); Threads.atomic_add!(sent, 1)
        t0 = time_ns(); while time_ns() - t0 < 100_000; end      # 10 kHz
    end
    kept = 0; t1 = time()
    while time() - t1 < T
        kept += length(_take!(cell).ring)
        period > 0 ? sleep(period) : (t0 = time_ns(); while time_ns() - t0 < 5_000; end)
    end
    stop[] = true; wait(t); (kept = kept, sent = sent[])
end
flood(0.0, 0.1); println("10 kHz flood for 1 s, take every 5 us:  ", flood(0.0, 1.0))
println("10 kHz flood for 1 s, take every 20 ms: ", flood(0.02, 1.0))
