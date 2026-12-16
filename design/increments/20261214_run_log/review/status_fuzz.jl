# The status log's round trip under thinning and slot reuse: each boundary's
# status encodes its ordinal; noisy boundaries (b % 3 == 0) ride in the heap table.
include(joinpath(@__DIR__, "thin_fuzz_setup.jl"))
kc(b) = R.KindCounts(b, ntuple(_ -> 0, 14)...)
function stat_at(b)
    w(i) = R.WriterStatus(i == 1 ? "harness" : "loop", b % 3 == 0 ? R.DiagValue[R.ThreadBudget(b, i)] : R.EMPTY_RECENT,
                        b % 3 == 0 ? kc(b + i) : R.KindCounts(), kc(b), isodd(b) ? nothing : Float64(b),
                        (nothing, :none, :running, :done)[mod(b, 4) + 1])
    R.FrameworkStatus([w(1), w(2)], R.PacerStatus(1.0, 0.0, 0.0, b, 0, 0.0, b, 0.0))
end
snap_at2(b) = R.Snapshot(Float64(b), b, b, base.table, base.build, stat_at(b))
function check2(every, max, n, b0)
    rl = R.RunLog(false, true, R._whole_ranges(table.blocks), Symbol[], ["harness", "loop"], every, max, table)
    R._reserve!(rl, table)
    for b in b0:b0+n
        R.log!(rl, snap_at2(b))
        for sl in R._retained_slots(rl)
            bb = R._stamp_at(rl, sl).boundary
            s, e = R._status_at(rl, sl), stat_at(bb)
            ok = s.pacer == e.pacer && all(1:2) do i
                a, c = s.writers[i], e.writers[i]
                a.who == c.who && a.recent == c.recent && a.suppressed === c.suppressed && a.totals === c.totals &&
                    a.heartbeat === c.heartbeat && a.task_state === c.task_state
            end
            ok || (R._release!(rl); return (every, max, b0, b, bb))
        end
    end
    nd = length(rl.noisy); R._release!(rl); nd
end
res = [check2(e, m, 30m*e + 11, b0) for e in (1, 2, 3), m in (1, 2, 3, 4, 5, 8, 9), b0 in (0, 5)]
println("results (noisy dict sizes or failure tuples): ", res)
