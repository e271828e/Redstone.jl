# Seams of decision 5 on this machine: what a refused reservation throws, whether
# `shared` changes anything visible, zero fill, accounting, and unmapping.
using Mmap
println("Julia ", VERSION, ", ", Sys.KERNEL, ", total memory ", Sys.total_memory() / 2^30, " GiB")
for shared in (true, false)
    live = Base.gc_live_bytes()
    a = Mmap.mmap(Matrix{Float64}, (10_240, 2^16); shared)   # 5.4 GB
    println("shared = $shared: ", sizeof(a) / 2^30, " GiB mapped, live heap +",
            (Base.gc_live_bytes() - live) / 2^20, " MiB, zero = ", a[1, 1] == 0 && a[end, end] == 0)
    a[:, 1] .= 1.0                       # commit one column
    t = @elapsed finalize(a)
    println("  finalize unmaps in ", round(t * 1e6; digits = 1), " µs")
end
for bytes in (2^47, 2^50, 2^60)
    try
        a = Mmap.mmap(Vector{UInt8}, bytes; shared = false)
        println(bytes, " bytes: mapped (", typeof(a), ")"); finalize(a)
    catch err
        println(bytes, " bytes: ", typeof(err), ": ", sprint(showerror, err))
    end
end
# Many reservations held at once, as two doors' logs would be.
held = [Mmap.mmap(Vector{UInt8}, 2^37; shared = false) for _ in 1:7]   # 7 × 128 GiB
println("held ", length(held), " mappings of 128 GiB at once")
foreach(finalize, held)
# A typed vector of a bits struct maps; a non-isbits one is refused.
struct Row; a::Float64; b::UInt8; end
println("bits struct maps: ", length(Mmap.mmap(Vector{Row}, 4; shared = false)))
try Mmap.mmap(Vector{String}, 4) catch err println("String: ", typeof(err)) end
