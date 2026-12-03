struct Vec3{T}
    x::T; y::T; z::T
end
Vec3(xs::Real...) = Vec3(promote(xs...)...)
f() = try Vec3() catch err; "caught in a function: $(typeof(err))" end
println(f())
call(g) = try g() catch err; "caught behind a dynamic call: $(typeof(err))" end
println(call(Vec3))
println("isva of the method a zero-argument call reaches: ", which(Vec3, Tuple{}).isva)
