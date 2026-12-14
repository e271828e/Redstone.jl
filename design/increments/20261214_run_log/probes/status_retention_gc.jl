# What a status log's retained diagnostics cost the collector (roadmap, step 1,
# decision 8). Builds the prototype's heap table for `rows` noisy rows, each
# with `per_row` records in the loop's `recent`, promotes it, then times young
# and full collections. Read-only against the real tree:
#   julia --project=<Redstone.jl> --startup-file=no -t auto status_retention_gc.jl <rows> <per_row> <kind>
using Redstone
using Redstone: DiagValue, KindCounts, StepFloor, OutOfClaimEntry, EMPTY_RECENT
using Statistics

const ROWS, PER_ROW = parse(Int, ARGS[1]), parse(Int, ARGS[2])
const KIND = Symbol(ARGS[3])
const WRITERS = 3                       # one device, the harness, the loop
const SURFACE = [:u, :v]

record(::Val{:step_floor}, i) = StepFloor(i * 1e-3, 1e-9, 1e-9, 3, :rejected)
record(::Val{:out_of_claim}, i) = OutOfClaimEntry(:w, i * 1.0, SURFACE, "device 1 (Pad)")

function build(rows, per_row, kind)
    noisy = Dict{Int,Vector{Tuple{Vector{DiagValue},KindCounts}}}()
    for slot in 1:rows
        recent = DiagValue[record(Val(kind), slot + j) for j in 1:per_row]
        noisy[slot] = [(w == WRITERS ? recent : EMPTY_RECENT, KindCounts()) for w in 1:WRITERS]
    end
    noisy
end

churn() = [Vector{Float64}(undef, 1024) for _ in 1:10]      # 81 kB of young garbage

function measure()
    young = Float64[]
    for _ in 1:200
        churn()
        push!(young, @elapsed GC.gc(false))
    end
    full = [(@elapsed GC.gc(true)) for _ in 1:9]
    (median(young), maximum(young), median(full), maximum(full))
end

GC.gc(true); GC.gc(true)
base_live = Base.gc_live_bytes()
noisy = build(ROWS, PER_ROW, KIND)
GC.gc(true); GC.gc(true)                # promote the table
live = Base.gc_live_bytes() - base_live
measure()                               # compile
(y_med, y_max, f_med, f_max) = measure()
println(join((ROWS, PER_ROW, KIND, round(live / 2^20, digits = 1),
              round(y_med * 1e3, digits = 3), round(y_max * 1e3, digits = 3),
              round(f_med * 1e3, digits = 2), round(f_max * 1e3, digits = 2),
              length(noisy)), '\t'))
