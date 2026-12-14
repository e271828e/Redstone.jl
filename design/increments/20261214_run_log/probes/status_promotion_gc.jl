# Whether a status log's retention of one diagnostic a boundary makes the
# collector sweep in full (roadmap, step 1, decision 8). Each iteration reports
# one `StepFloor` through a real cell and folds it into a real account, as a
# frame does. `drop` lets the drained ring die. `retain` keeps it in the
# prototype's heap table under §11.2's policy: `log_max` rows, the stride
# doubling at each fill and one abandoned row released per retained append.
# `rolling` keeps every boundary in 65 536 slots reused in turn, which is not
# the log's policy and is here for contrast. Unpaced: the collector's triggers
# count allocation, not time.
#   julia --project=<Redstone.jl> --startup-file=no -t auto status_promotion_gc.jl <drop|retain|rolling> <boundaries>
using Redstone
using Redstone: DiagValue, DiagCell, EMPTY_DIAG, EMPTY_RECENT, KindCounts, StepFloor,
                WriterAccount, report_cell!, _fold!

const MODE = Symbol(ARGS[1])
const BOUNDARIES = parse(Int, ARGS[2])
const WRITERS, LOG_MAX = 3, 65_536

function run(boundaries, mode)
    cell, account = DiagCell(EMPTY_DIAG), WriterAccount()
    noisy = Dict{Int,Vector{Tuple{Vector{DiagValue},KindCounts}}}()
    stride, kept, abandoned = 1, Int[], Int[]
    for i in 1:boundaries
        report_cell!(cell, StepFloor(i * 1e-3, 1e-9, 1e-9, 3, :rejected))
        _fold!(account, cell)
        recent, suppressed = account.recent, account.suppressed
        account.recent, account.suppressed = EMPTY_RECENT, KindCounts()
        mode === :drop && continue
        entry = [(w == WRITERS ? recent : EMPTY_RECENT, suppressed) for w in 1:WRITERS]
        if mode === :rolling
            noisy[mod1(i, LOG_MAX)] = entry
            continue
        end
        i % stride == 0 || continue
        if isempty(abandoned) && length(kept) == LOG_MAX
            stride *= 2
            abandoned, kept = kept[1:2:end], kept[2:2:end]
            i % stride == 0 || continue
        end
        isempty(abandoned) || delete!(noisy, pop!(abandoned))
        noisy[i] = entry
        push!(kept, i)
    end
    length(noisy)
end

run(1000, MODE)
GC.gc(true); GC.gc(true)
before = Base.gc_num()
run(BOUNDARIES, MODE)
after = Base.gc_num()
println(join((ARGS[1], BOUNDARIES, after.pause - before.pause, after.full_sweep - before.full_sweep,
              round((after.total_time - before.total_time) / 1e6, digits = 2)), '\t'))
