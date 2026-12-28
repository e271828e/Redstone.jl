using LinearAlgebra, BenchmarkTools, ForwardDiff, Printf, Random
import LinearAlgebra: BlasInt
include("lu.jl")
struct Tg end; const D = ForwardDiff.Dual{Tg,Float64,8}
@noinline keep_result(f::F, args::Vararg{Any,N}) where {F,N} = (Base.donotdelete(@noinline f(args...)); nothing)
allocated_bytes(f::F, args::Vararg{Any,N}) where {F,N} = @allocated keep_result(f, args...)
println(BLAS.get_config(), " getrf! methods with ipiv: ", hasmethod(LAPACK.getrf!, Tuple{Matrix{Float64},Vector{BlasInt}}))
f_lu!(W, A) = (copyto!(W, A); lu!(W); nothing)
f_rf!(W, A, ip) = (copyto!(W, A); LAPACK.getrf!(W, ip; check = false); nothing)
f_pl!(W, A, p) = (copyto!(W, A); plain_lu!(W, p); nothing)
f_cp!(W, A) = (copyto!(W, A); nothing)
s_ld!(y, F, b) = (copyto!(y, b); ldiv!(F, y); nothing)
s_wrap!(y, W, ip, b) = (copyto!(y, b); ldiv!(LU(W, ip, zero(BlasInt)), y); nothing)     # the wrapper built at the call
s_rs!(y, W, ip, b) = (copyto!(y, b); LAPACK.getrs!('N', W, ip, y); nothing)
s_pl!(y, W, p, b) = (copyto!(y, b); plain_solve!(W, p, y); nothing)
BenchmarkTools.DEFAULT_PARAMETERS.seconds = 0.4
ns(b) = minimum(b).time
Random.seed!(1)
for threads in (BLAS.get_num_threads(), 1)
    BLAS.set_num_threads(threads)
    println("BLAS threads ", threads, "   times in ns, the copy in included; [bytes]")
    @printf("%4s %8s | %17s %14s %14s | %14s %14s %14s %14s | %12s %12s\n", "n", "copy", "lu!", "getrf!(ipiv)", "plain LU", "ldiv! LU", "ldiv! wrapped", "getrs!", "plain solve", "plain Dual8", "ldiv! Dual8")
    for n in (4, 8, 16, 32, 50, 100, 150, 200)
        A = randn(n, n) + 3I; b = randn(n); W = similar(A); y = similar(b); ip = zeros(BlasInt, n); p = zeros(Int, n)
        W2 = copy(A); plain_lu!(W2, p); W3 = copy(A); LAPACK.getrf!(W3, ip); F = lu(A)
        bd = D[D(b[i], ForwardDiff.Partials(ntuple(j -> randn(), 8))) for i in 1:n]; yd = similar(bd)
        x = A \ b; s_pl!(y, W2, p, b); @assert norm(y - x) < 1e-9 * norm(x); s_rs!(y, W3, ip, b); @assert norm(y - x) < 1e-9 * norm(x)
        s_pl!(yd, W2, p, bd); @assert norm(ForwardDiff.value.(yd) - x) < 1e-9 * norm(x)
        @assert norm([ForwardDiff.partials(v, 3) for v in yd] - A \ [ForwardDiff.partials(v, 3) for v in bd]) < 1e-8 * norm(x)
        dual_ldiv = try s_ld!(yd, F, bd); s_ld!(yd, F, bd); (ns(@benchmark s_ld!($yd, $F, $bd)), allocated_bytes(s_ld!, yd, F, bd)) catch; (NaN, -1) end
        foreach(_ -> (f_lu!(W, A); f_rf!(W, A, ip); f_pl!(W, A, p); s_ld!(y, F, b); s_wrap!(y, W3, ip, b); s_rs!(y, W3, ip, b)), 1:2)
        t = (ns(@benchmark f_cp!($W, $A)), ns(@benchmark f_lu!($W, $A)), ns(@benchmark f_rf!($W, $A, $ip)), ns(@benchmark f_pl!($W, $A, $p)),
             ns(@benchmark s_ld!($y, $F, $b)), ns(@benchmark s_wrap!($y, $W3, $ip, $b)), ns(@benchmark s_rs!($y, $W3, $ip, $b)), ns(@benchmark s_pl!($y, $W2, $p, $b)), ns(@benchmark s_pl!($yd, $W2, $p, $bd)))
        a = (allocated_bytes(f_lu!, W, A), allocated_bytes(f_rf!, W, A, ip), allocated_bytes(f_pl!, W, A, p), allocated_bytes(s_ld!, y, F, b),
             allocated_bytes(s_wrap!, y, W3, ip, b), allocated_bytes(s_rs!, y, W3, ip, b), allocated_bytes(s_pl!, y, W2, p, b), allocated_bytes(s_pl!, yd, W2, p, bd))
        @printf("%4d %8.0f | %10.0f [%4d] %8.0f [%3d] %8.0f [%3d] | %8.0f [%3d] %8.0f [%3d] %8.0f [%3d] %8.0f [%3d] | %7.0f [%d] %7.0f [%d]\n",
                n, t[1], t[2], a[1], t[3], a[2], t[4], a[3], t[5], a[4], t[6], a[5], t[7], a[6], t[8], a[7], t[9], a[8], dual_ldiv...)
        flush(stdout)
    end
end
