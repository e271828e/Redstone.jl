# Outside Redstone: a chain of 16 links, each reading the cell the last one wrote
# through offsets held in memory, as a chunk of gains does. `tight` is the bare
# chain. `spaced` adds one plain store to an unrelated object between links.
mutable struct Mark
    a::Int
    b::Int
end
struct Links
    e::NTuple{16,Int}
    o::NTuple{16,Int}
    k::NTuple{16,Float64}
end
@generated function tight!(buf::Vector{Float64}, l::Links)
    Expr(:block, [:(@inbounds buf[l.o[$i]] = l.k[$i] * buf[l.e[$i]]) for i in 1:16]..., :nothing)
end
@generated function spaced!(buf::Vector{Float64}, l::Links, mark::Mark)
    Expr(:block, [:(mark.a = $i; mark.b = l.e[$i]; @inbounds buf[l.o[$i]] = l.k[$i] * buf[l.e[$i]])
                  for i in 1:16]..., :nothing)
end
@noinline tight_call!(buf, l) = tight!(buf, l)
@noinline spaced_call!(buf, l, mark) = spaced!(buf, l, mark)
function run_tight!(buf, l, n)
    for _ in 1:n; tight_call!(buf, l); end
end
function run_spaced!(buf, l, mark, n)
    for _ in 1:n; spaced_call!(buf, l, mark); end
end
function least(f, n)
    best = typemax(UInt64)
    for _ in 1:300
        t0 = time_ns(); f(); best = min(best, time_ns() - t0)
    end
    best / (16n)
end
buf = fill(1.0, 32)
# "ring": link 1 reads the cell link 16 wrote, so successive calls form one
# dependency chain and the time per link is its latency. "chain": link 1 reads
# a cell nobody writes, so successive calls overlap in the processor's window.
# "fan": every link reads cell 1.
ring = Links(ntuple(i -> i, 16), ntuple(i -> i == 16 ? 1 : i + 1, 16), ntuple(_ -> 1.0, 16))
chain = Links(ntuple(i -> i, 16), ntuple(i -> i + 1, 16), ntuple(_ -> 1.0, 16))
fan = Links(ntuple(_ -> 1, 16), ntuple(i -> i + 1, 16), ntuple(_ -> 1.0, 16))
mark = Mark(0, 0)
n = 20_000
for (name, l) in (("ring", ring), ("chain", chain), ("fan", fan))
    run_tight!(buf, l, 10); run_spaced!(buf, l, mark, 10)
    for r in 1:3
        println(rpad(name, 6), " tight ", round(least(() -> run_tight!(buf, l, n), n); digits = 3),
                " ns/link   spaced ", round(least(() -> run_spaced!(buf, l, mark, n), n); digits = 3), " ns/link")
    end
end
