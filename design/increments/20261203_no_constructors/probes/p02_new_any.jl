# The same rebuild from an `Any[]` buffer, and `Expr(:new)` on a primitive type.
# Loads nothing.
struct WR{T}; v::T; n::Int; WR(v::T) where {T} = new{T}(v, 0); end
struct Outer{T}; w::WR{T}; c::Char; end
@generated function rebuild(::Type{P}, buffer::AbstractVector) where {P}
    Expr(:new, P, (:(buffer[$i]) for i in 1:fieldcount(P))...)
end
println("Any buffer, right types : ", rebuild(WR{Float64}, Any[1.5, 2]))
for bad in (Any[1, 2], Any[1.5, 2.0], Any["a", 2])
    try
        println("Any buffer, wrong types : ", rebuild(WR{Float64}, bad))
    catch err
        println("Any buffer, wrong types : ", bad, " -> ", typeof(err), ": ", sprint(showerror, err))
    end
end
try
    @eval @generated newchar() = Expr(:new, Char)
    println("new Char: ", repr(newchar()))
catch err
    println("new Char -> ", typeof(err), ": ", first(sprint(showerror, err), 120))
end
println(VERSION)
