# The walk's call on a FieldVector whose only constructor takes no arguments,
# run alone: StaticArrays' catch-all vararg method is what the call reaches.
using StaticArrays
struct Unit3 <: FieldVector{3,Float64}
    x::Float64; y::Float64; z::Float64
    Unit3() = new(1.0, 0.0, 0.0)
end
println("which: ", which(Unit3, Tuple{Float64,Float64,Float64}))
f(a, b, c) = try Unit3(a, b, c) catch err; err end
r = f(1.0, 2.0, 3.0)
println("inside a function: ", r isa Exception ? typeof(r) : r)
r isa Exception && println(first(sprint(showerror, r), 300))
