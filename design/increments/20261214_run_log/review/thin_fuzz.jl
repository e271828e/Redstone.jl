# My own oracle for the thinning: the old SnapshotLog algorithm of 913f2a93, on
# ordinals, against RunLog driven by synthetic snapshots whose boundary is set
# and whose every Float64 cell holds the boundary, so a reused slot shows.
using Test, StaticArrays, LinearAlgebra, ForwardDiff, Redstone
const T = joinpath(@__DIR__, "..", "wt_gate", "test")
include(joinpath(T, "imports.jl")); include(joinpath(T, "fixtures.jl")); include(joinpath(T, "utils.jl"))
const R = Redstone

# the old code, verbatim in logic: snaps with `nothing`, cursor over odd indices, compaction
mutable struct Old
    log_max::Int; stride::Int; first::Union{Nothing,Int}; last::Union{Nothing,Int}
    snaps::Vector{Union{Nothing,Int}}; live::Int; cursor::Int
end
Old(every, max) = Old(max, every, nothing, nothing, Union{Nothing,Int}[], 0, 0)
function oldlog!(o::Old, b::Int)
    if o.first === nothing
        o.first = b
    else
        ord = b - o.first
        ord % o.stride == 0 && oldretain!(o, b)
    end
    o.last = b
end
function oldretain!(o::Old, b)
    if o.cursor == 0 && o.live == o.log_max
        o.stride *= 2; o.cursor = 1
        (b - o.first) % o.stride == 0 || return
    end
    if o.cursor > 0
        o.snaps[o.cursor] = nothing; o.live -= 1; o.cursor += 2
        o.cursor > o.log_max && (filter!(!isnothing, o.snaps); o.cursor = 0)
    end
    push!(o.snaps, b); o.live += 1
end
function oldretained(o::Old)
    o.first === nothing && return Int[]
    r = [o.first; Int[s for s in o.snaps if s !== nothing]]
    o.last == r[end] || push!(r, o.last)
    r
end

sim = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
init!(sim, set(u = (in = 0.0,)))
base = latest(sim)
table = sim.model.exec.table
function snap_at(b)
    blocks = map(blk -> (c = copy(blk); eltype(c) == Float64 && fill!(c, Float64(b)); c), base.table.blocks)
    R.Snapshot(Float64(b), b, b, R.SignalTable(blocks), base.build, base.status)
end

function check(every, max, n, b0; every_step = true)
    names = String["harness", "loop"]
    rl = R.RunLog(true, true, R._whole_ranges(table.blocks), Symbol[], names, every, max, table)
    R._reserve!(rl, table)
    o = Old(every, max)
    snaps = [snap_at(b) for b in b0:b0+n]
    bad = nothing
    for (i, s) in enumerate(snaps)
        R.log!(rl, s); oldlog!(o, s.boundary)
        if every_step || i == length(snaps)
            slots = R._retained_slots(rl)
            got = [R._stamp_at(rl, sl).boundary for sl in slots]
            want = oldretained(o)
            vals = [all(==(Float64(R._stamp_at(rl, sl).boundary)), rl.pages[R._page_column(rl, sl)[1]].cells[1][:, R._page_column(rl, sl)[2]]) for sl in slots]
            ok = got == want && all(vals) && rl.live ≤ max && rl.n_slots ≤ (max == typemax(Int) ? typemax(Int) : max + 2) &&
                 allunique(slots) && length(rl.free) ≤ 4
            if !ok
                bad = (every, max, n, b0, i, got, want, vals, length(rl.free))
                break
            end
        end
    end
    R._release!(rl)
    bad
end

fails = Any[]
for every in (1, 2, 3, 5), max in (1, 2, 3, 4, 5, 6, 7, 8, 9, 15, 16, 17, 31, 32, 33), b0 in (0, 1, 4, 1001)
    n = 40 * max * every + 37
    r = check(every, max, n, b0)
    r === nothing || push!(fails, r)
end
# long runs, checked at the end and sampled
for (every, max, n) in ((1, 64, 200_000), (1, 65, 200_000), (3, 100, 300_000), (1, 1, 100_000), (7, 13, 150_000), (1, typemax(Int), 300_000))
    r = check(every, max, n, 17; every_step = false)
    r === nothing || push!(fails, r)
end
println("fails: ", length(fails))
foreach(f -> println(f[1:5], " got=", f[6][1:min(end,20)], " want=", f[7][1:min(end,20)], " vals_ok=", all(f[8]), " free=", f[9]), first(fails, 5))
println("LOG_MAPPED at end: ", R.LOG_MAPPED[])
