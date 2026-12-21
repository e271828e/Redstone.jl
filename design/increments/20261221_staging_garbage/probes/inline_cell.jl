# inline_cell.jl: does an `@atomic` field holding a whole bits batch allocate, and what does it cost?
#   julia --startup-file=no --project=<repo>/test inline_cell.jl
# Each row prints the bytes allocated over 100 000 calls and the ns per call, on one task.
using StaticArrays: SVector
struct Batch{V<:Tuple,M<:Tuple}; staged::V; mask::M; end
mutable struct Cell{B}; @atomic pending::B; end
@generated function merged(h::Batch{V,M}, i::Batch{V,M}) where {V,M}
    n = fieldcount(M)
    :(Batch{V,M}(($([:(i.mask[$k] ? i.staged[$k] : h.staged[$k]) for k in 1:n]...),),
                 ($([:(h.mask[$k] | i.mask[$k]) for k in 1:n]...),)))
end
stage!(c::Cell{B}, inc::B) where {B} = (@atomic c.pending merged inc; nothing)
drain!(c::Cell{B}, blank::B) where {B} = @atomicswap c.pending = blank
function run_stage(c, inc, n)
    g = Base.gc_num(); t = time_ns()
    for _ in 1:n; stage!(c, inc); end
    (Base.GC_Diff(Base.gc_num(), g).allocd, (time_ns() - t) / n)
end
function run_drain(c, blank, inc, n)
    acc = 0; g = Base.gc_num(); t = time_ns()
    for _ in 1:n; stage!(c, inc); acc += drain!(c, blank).mask[1]; end
    (Base.GC_Diff(Base.gc_num(), g).allocd, (time_ns() - t) / n, acc)
end
function run_quiet(c, blank, n)
    acc = 0; g = Base.gc_num(); t = time_ns()
    for _ in 1:n; acc += drain!(c, blank).mask[1]; end
    (Base.GC_Diff(Base.gc_num(), g).allocd, (time_ns() - t) / n, acc)
end
for (label, values) in (("4 mixed faces", (0.5, 1.0, SVector(1.0, 2.0, 3.0), -0.5)),
                        ("300 Float64 faces", ntuple(k -> Float64(k), 300)))
    n = length(values)
    blank = Batch(values, ntuple(_ -> false, n))
    inc = Batch(values, ntuple(k -> k == 1, n))
    c = Cell(blank)
    println(label, ": sizeof(batch) = ", sizeof(blank), " B, isbits = ", isbits(blank))
    run_stage(c, inc, 10); run_drain(c, blank, inc, 10); run_quiet(c, blank, 10)
    println("  stage (merge in place):   ", run_stage(c, inc, 100_000))
    println("  stage then drain:         ", run_drain(c, blank, inc, 100_000))
    println("  quiet drain (swap blank): ", run_quiet(c, blank, 100_000))
end
println(VERSION)
