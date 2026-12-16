using Redstone, StaticArrays
import Redstone: x_init, y_types, y_state, x_deriv
using Redstone: AbstractComponent, Group, Simulation, init!, run!, step!
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
model(n = 160) = Group(NamedTuple{ntuple(i -> Symbol(:w, i), n)}(ntuple(_ -> Wide{64}(), n)))
small() = Group((; w1 = Wide{4}()))
footprint() = begin
    out = read(`footprint -p $(getpid())`, String)
    m = match(r"phys_footprint:\s+([\d.]+)\s*(\w+)", out)
    m === nothing && (m = match(r"Footprint:\s+([\d.]+)\s*(\w+)", out))
    m === nothing ? -1.0 : parse(Float64, m.captures[1]) * (m.captures[2] == "GB" ? 1024 : m.captures[2] == "KB" ? 1/1024 : 1)
end
mb(x) = round(x / 2^20; digits = 1)
