# A closure that captures a `Float64`, rebuilt through `Expr(:new)` at `Float64`
# and at a `Dual`. Loads no Redstone. Run with `--project=test` for the packages.
using ForwardDiff
const D = ForwardDiff.Dual{Nothing,Float64,1}
f = let k = 2.0; x -> k * x end
P = typeof(f)
@generated rebuild(::Type{Q}, buffer::AbstractVector) where {Q} =
    Expr(:new, Q, (:(buffer[$i]) for i in 1:fieldcount(Q))...)
println("type ", P, "  isbits=", isbitstype(P), "  fields=", fieldnames(P), " ", fieldtypes(P), "  parameters=", P.parameters)
g = rebuild(P, [3.0])
println("new at Float64: ", g(10.0), "  same type=", typeof(g) === P)
PD = P.name.wrapper{D}
h = rebuild(PD, [D(3.0)])
println("new at Dual:    ", h(10.0))
println("hasmethod(P, Tuple{Float64}) = ", hasmethod(P, Tuple{Float64}))
