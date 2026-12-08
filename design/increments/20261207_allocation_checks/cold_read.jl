# Trial probe (roadmap_test_suite.md, R18): what `allocated_bytes` reads on a
# call never made before, with no warm-up. Run as forms.jl is.
using StaticArrays, LinearAlgebra
@noinline keep_result(f::F, args::Vararg{Any,N}) where {F,N} =
    (Base.donotdelete(@noinline f(args...)); nothing)
allocated_bytes(f::F, args::Vararg{Any,N}) where {F,N} = @allocated keep_result(f, args...)

static_chain(x) = sum(abs2, SVector(x, 2x, 3x)) + exp(x)          # clean, every call resolved at compile time
deeper(A, x) = norm(A * SVector(x, x, x)) + det(A)                # clean, more code behind it
const CELL = Ref{Any}(x -> x + 1.0)
dynamic_inside(x) = (CELL[](x); nothing)                          # a dynamic call, its callee never compiled

function cold()
    A = @SMatrix rand(3, 3)
    println(rpad("static_chain, first read and second", 40), lpad(allocated_bytes(static_chain, 1.5), 8),
            lpad(allocated_bytes(static_chain, 1.5), 8))
    println(rpad("deeper, first read and second", 40), lpad(allocated_bytes(deeper, A, 1.5), 8),
            lpad(allocated_bytes(deeper, A, 1.5), 8))
    println(rpad("dynamic_inside, first read and second", 40), lpad(allocated_bytes(dynamic_inside, 1.5), 8),
            lpad(allocated_bytes(dynamic_inside, 1.5), 8))
end
cold()
