using Mmap
mp(n) = ccall(:jl_mmap, Ptr{Cvoid}, (Ptr{Cvoid}, Csize_t, Cint, Cint, RawFD, Int64), C_NULL, n,
          Mmap.PROT_READ | Mmap.PROT_WRITE, Mmap.MAP_PRIVATE | Mmap.MAP_ANONYMOUS, Base.INVALID_OS_HANDLE, 0)
for e in 30:46
    p = mp(2^e); ok = reinterpret(Int, p) != -1
    println(e, " ", ok); ok && ccall(:munmap, Cint, (Ptr{Cvoid}, Csize_t), p, 2^e)
end
# how many 2^36 can be held at once
ps = Ptr{Cvoid}[]
for i in 1:4000
    p = mp(2^36); reinterpret(Int, p) == -1 && (println("held ", i-1, " x 64GB = ", (i-1)*64, " GB"); break)
    push!(ps, p)
end
foreach(p -> ccall(:munmap, Cint, (Ptr{Cvoid}, Csize_t), p, 2^36), ps)
