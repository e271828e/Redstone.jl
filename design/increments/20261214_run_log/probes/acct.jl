using Mmap
live() = (GC.gc(); Base.gc_live_bytes() / 2^20)
a0 = live()
v = Vector{Float64}(undef, 10^8);            a1 = live()
m = Mmap.mmap(Vector{Float64}, 10^8);        a2 = live()
println("live MB: start ", round(a0; digits=1), "  after heap 800 MB array ", round(a1; digits=1),
        "  after mmap 800 MB array ", round(a2; digits=1))
println("mmap zero-filled: ", m[1] == 0.0 && m[end] == 0.0, "   type ", typeof(m))
M = Mmap.mmap(Matrix{Float64}, (10240, 800)); println("matrix ok: ", size(M), " ", typeof(M))
t = @elapsed finalize(m); println("finalize (munmap) took ms: ", round(1e3t; digits=3))
try; Mmap.mmap(Vector{Any}, 10); catch e; println("ref eltype: ", typeof(e)); end
