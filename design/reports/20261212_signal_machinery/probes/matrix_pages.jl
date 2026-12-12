using Redstone
const R = Redstone

# a sibling wrapper, as the "wrap" option would need
struct ColumnStore{T,B<:AbstractVector{T}}
    buffer::B
end

const key = R._cell_key(Float64)
bundle_of(store) = R.StoreBundle(NamedTuple{(key,)}((store,)))

w, n = 4, 6                                   # cells × boundaries
cells = reshape(collect(1.0:w*n), w, n)
addr = R.CellAddr{Float64,1}((2,))            # some cell of the table
r = 5

# 1. can CellStore hold a column view?
println("CellStore(view): ", try; R.CellStore(view(cells, :, r)); "accepted"; catch e; "refused, " * string(typeof(e)); end)
converted = R.CellStore{Float64}(view(cells, :, r))
println("CellStore{Float64}(view) aliases the matrix: ", Base.mightalias(converted.buffer, cells))

# 2. does vec(matrix) give a Vector over the same memory?
flat = vec(cells)
println("vec(cells) isa Vector: ", flat isa Vector{Float64}, ", aliases: ", pointer(flat) == pointer(cells))

# 3. three ways to read the cell at boundary r
copy_read(cells, addr, r) = R.gather_cell(bundle_of(R.CellStore(cells[:, r])), addr)
flat_read(page, addr, r, w) = R.gather_cell(page, R.CellAddr{Float64,1}((addr.offsets[1] + (r - 1) * w,)))
view_read(cells, addr, r) = R.gather_cell(bundle_of(ColumnStore(view(cells, :, r))), addr)

page = bundle_of(R.CellStore(vec(cells)))
t_flat = @elapsed a = flat_read(page, addr, r, w)
t_view = @elapsed b = view_read(cells, addr, r)
c = copy_read(cells, addr, r)
println("values agree: ", a == b == c, "  (", a, ")")
println("first call, flat + shifted address: ", round(t_flat * 1e3, digits = 2), " ms")
println("first call, column view:            ", round(t_view * 1e3, digits = 2), " ms")

# 4. a column gathered over all boundaries, as series does
function column_flat(page, addr, w, n)
    out = Vector{Float64}(undef, n)
    for r in 1:n; out[r] = flat_read(page, addr, r, w); end
    out
end
function column_view(cells, addr, n)
    out = Vector{Float64}(undef, n)
    for r in 1:n; out[r] = view_read(cells, addr, r); end
    out
end
big = rand(10_240, 2000); bigpage = bundle_of(R.CellStore(vec(big)))
column_flat(bigpage, addr, 10_240, 2000); column_view(big, addr, 2000)
println("columns agree: ", column_flat(bigpage, addr, 10_240, 2000) == column_view(big, addr, 2000))
println("bytes, flat: ", @allocated(column_flat(bigpage, addr, 10_240, 2000)),
        "  view: ", @allocated(column_view(big, addr, 2000)))
tf = minimum(@elapsed(column_flat(bigpage, addr, 10_240, 2000)) for _ in 1:200)
tv = minimum(@elapsed(column_view(big, addr, 2000)) for _ in 1:200)
println("2000 reads, flat: ", round(tf * 1e6, digits = 1), " µs  view: ", round(tv * 1e6, digits = 1), " µs")
