# Per-leaf gather and scatter through the real `SignalTable` against one load
# and one store on a byte buffer. Each cell is copied to its neighbour, so the
# compiler cannot remove the work. The first-call figures include the sweep's
# own compilation. Read-only, from the repository root:
#   julia --project=. --startup-file=no design/reports/20261214_bits_only_signals/probes/byte_table.jl
using Redstone, StaticArrays
using Redstone: SignalTable, CellAddr, gather_cell, scatter_cell!, leaf_eltypes, leaf_types, _cell_key

struct Mixed; a::Float64; n::Int; flag::Bool; v::SVector{3,Float64}; end
struct Wide; x::SVector{64,Float64}; k::NTuple{8,Int}; on::NTuple{8,Bool}; end

function table_for(::Type{P}, ncells) where {P}
    eltypes = leaf_eltypes(P)
    counts = [count(==(L), leaf_types(P)) for L in eltypes]
    blocks = NamedTuple{Tuple(_cell_key.(eltypes))}(Tuple(zeros(L, c * ncells) for (L, c) in zip(eltypes, counts)))
    SignalTable(blocks), [CellAddr{P,length(eltypes)}(Tuple((i - 1) * c for c in counts)) for i in 1:ncells]
end

struct ByteAddr{P}; offset::Int; end
@inline gather_bytes(buf::Vector{UInt8}, a::ByteAddr{P}) where {P} =
    GC.@preserve buf unsafe_load(Ptr{P}(pointer(buf) + a.offset))
@inline scatter_bytes!(buf::Vector{UInt8}, a::ByteAddr{P}, v::P) where {P} =
    (GC.@preserve buf unsafe_store!(Ptr{P}(pointer(buf) + a.offset), v); nothing)

function sweep_blocks!(table, addrs, reps)
    for _ in 1:reps, i in 1:length(addrs)-1
        scatter_cell!(table, addrs[i + 1], gather_cell(table, addrs[i]))
    end
end
function sweep_bytes!(buf, addrs, reps)
    for _ in 1:reps, i in 1:length(addrs)-1
        scatter_bytes!(buf, addrs[i + 1], gather_bytes(buf, addrs[i]))
    end
end

for P in (Float64, SVector{3,Float64}, Mixed, Wide)
    n = 1000
    table, addrs = table_for(P, n)
    buf, baddrs = zeros(UInt8, n * sizeof(P)), [ByteAddr{P}((i - 1) * sizeof(P)) for i in 1:n]
    first_blocks = @elapsed sweep_blocks!(table, addrs, 1)
    first_bytes = @elapsed sweep_bytes!(buf, baddrs, 1)
    reps = 2000
    t_blocks = minimum(@elapsed(sweep_blocks!(table, addrs, reps)) for _ in 1:5) / (reps * n)
    t_bytes = minimum(@elapsed(sweep_bytes!(buf, baddrs, reps)) for _ in 1:5) / (reps * n)
    alloc = (@allocated(sweep_blocks!(table, addrs, 1)), @allocated(sweep_bytes!(buf, baddrs, 1)))
    println(rpad(nameof(P), 10), " leaves=", length(leaf_types(P)), " blocks=", length(leaf_eltypes(P)),
            " sizeof=", sizeof(P), "  ns/cell blocks=", round(t_blocks * 1e9, digits = 2),
            " bytes=", round(t_bytes * 1e9, digits = 2),
            "  first call s blocks=", round(first_blocks, digits = 3), " bytes=", round(first_bytes, digits = 3),
            "  alloc=", alloc)
end
