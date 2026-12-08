# Trial probe (roadmap_test_suite.md, R18): `allocated_bytes` on a callee that
# is a type. The canary first read 32 on `Ref`, where a function reads 16. Each
# call is read twice, the first read being the function's first use. Run as
# forms.jl is.
using StaticArrays
@noinline keep_result(f::F, args::Vararg{Any,N}) where {F,N} =
    (Base.donotdelete(@noinline f(args...)); nothing)
allocated_bytes(f::F, args::Vararg{Any,N}) where {F,N} = @allocated keep_result(f, args...)

fresh(x) = Ref(x)
function rows()
    for (label, f, args) in (("fresh, a function", fresh, (1.0,)),
                             ("x -> Ref(x)", x -> Ref(x), (1.0,)),
                             ("Ref", Ref, (1.0,)),
                             ("Base.RefValue", Base.RefValue, (1.0,)),
                             ("Base.RefValue{Float64}", Base.RefValue{Float64}, (1.0,)),
                             ("Complex, clean", Complex, (1.0, 2.0)),
                             ("SVector{2, Float64}, clean", SVector{2, Float64}, (1.0, 2.0)),
                             ("+, clean", +, (1.0, 2.0)))
        f(args...)
        println(rpad(label, 30), lpad(allocated_bytes(f, args...), 6), lpad(allocated_bytes(f, args...), 6))
    end
end
rows()
println("typed at the site, as a test writes it:")
function sites()
    Ref(1.0)
    println(rpad("  allocated_bytes(Ref, 1.0)", 44), lpad(allocated_bytes(Ref, 1.0), 6), lpad(allocated_bytes(Ref, 1.0), 6))
    println(rpad("  allocated_bytes(fresh, 1.0)", 44), lpad(allocated_bytes(fresh, 1.0), 6), lpad(allocated_bytes(fresh, 1.0), 6))
    println(rpad("  allocated_bytes(Base.RefValue{Float64}, 1.0)", 44), lpad(allocated_bytes(Base.RefValue{Float64}, 1.0), 6))
    println(rpad("  allocated_bytes(SVector{2, Float64}, 1.0, 2.0)", 44), lpad(allocated_bytes(SVector{2, Float64}, 1.0, 2.0), 6))
    println(rpad("  allocated_bytes(+, 1.0, 2.0)", 44), lpad(allocated_bytes(+, 1.0, 2.0), 6))
end
sites()

println("a type as an argument, and a constructor wrapped in a function:")
function more()
    convert(Float64, 1); convert(Int, 1.0)
    println(rpad("  allocated_bytes(convert, Float64, 1), clean", 54), lpad(allocated_bytes(convert, Float64, 1), 6))
    println(rpad("  allocated_bytes(x -> convert(Float64, x), 1), clean", 54), lpad(allocated_bytes(x -> convert(Float64, x), 1), 6))
    println(rpad("  allocated_bytes(x -> Complex(x, 2.0), 1.0), clean", 54), lpad(allocated_bytes(x -> Complex(x, 2.0), 1.0), 6))
    println(rpad("  allocated_bytes((a, b) -> SVector(a, b), 1.0, 2.0)", 54), lpad(allocated_bytes((a, b) -> SVector(a, b), 1.0, 2.0), 6))
    println(rpad("  allocated_bytes(x -> Ref(x), 1.0), allocates 16", 54), lpad(allocated_bytes(x -> Ref(x), 1.0), 6))
end
more()
