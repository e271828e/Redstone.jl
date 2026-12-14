# What a log's heap pages of reference cells cost the collector (the
# publication-garbage roadmap, step 1, decision 8, before the retirement). A `Matrix{Handle}` of `cells` × 65 538 boundaries holds
# references to `cells` handles frozen before the run, as a field handle is
# (§4.4). `fresh` stores a handle over a newly allocated vector per cell and
# boundary instead, an opaque leaf a component rebuilds at every sweep. An
# immutable struct is stored inline, so a `Handle` element is its one
# reference and no box. Each timed young collection follows one boundary's
# write of a column. The rows are split into pages of `rows_per_page`, one
# matrix each, and the default is one page for them all.
#   julia --project=. --startup-file=no -t auto design/reports/20261214_bits_only_signals/probes/reference_pages_gc.jl <cells> <frozen|fresh> [rows_per_page]
using Redstone
using Statistics

struct Handle
    data::Vector{Float64}
end

const CELLS, MODE = parse(Int, ARGS[1]), Symbol(ARGS[2])
const ROWS = 65_538
const PER_PAGE = length(ARGS) > 2 ? parse(Int, ARGS[3]) : ROWS

churn() = [Vector{Float64}(undef, 1024) for _ in 1:10]      # 81 kB of young garbage

function fill_pages!(pages, handles, data, mode)
    for page in pages, row in axes(page, 2), cell in axes(page, 1)
        page[cell, row] = mode === :fresh ? Handle(zeros(1)) : handles[cell]
    end
end

function measure!(pages, handles, data, mode)
    young = Float64[]
    for i in 1:200
        page = pages[1]
        for cell in axes(page, 1)
            page[cell, i] = mode === :fresh ? Handle(zeros(1)) : handles[cell]
        end
        churn()
        push!(young, @elapsed GC.gc(false))
    end
    full = [(@elapsed GC.gc(true)) for _ in 1:9]
    (median(young), maximum(young), median(full), maximum(full))
end

data = zeros(8)
handles = [Handle(data) for _ in 1:CELLS]
GC.gc(true); GC.gc(true)
base_live = Base.gc_live_bytes()
pages = [Matrix{Handle}(undef, CELLS, min(PER_PAGE, ROWS - first + 1)) for first in 1:PER_PAGE:ROWS]
fill_pages!(pages, handles, data, MODE)
GC.gc(true); GC.gc(true)
live = Base.gc_live_bytes() - base_live
measure!(pages, handles, data, MODE)
(y_med, y_max, f_med, f_max) = measure!(pages, handles, data, MODE)
println(join((CELLS, MODE, PER_PAGE, round(live / 2^20, digits = 1),
              round(y_med * 1e3, digits = 3), round(y_max * 1e3, digits = 3),
              round(f_med * 1e3, digits = 2), round(f_max * 1e3, digits = 2)), '\t'))
