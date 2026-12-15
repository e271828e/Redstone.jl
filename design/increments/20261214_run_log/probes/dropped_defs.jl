using Redstone, StaticArrays
import Redstone: x_init, y_types, y_state, x_deriv
using Redstone: AbstractComponent, Group, Simulation, init!, run!
struct Wide{N} <: AbstractComponent end
x_init(::Wide) = (q = 0.0,)
y_types(::Wide{N}) where {N} = (v = SVector{N,Float64},)
y_state(::Wide{N}, (; x)) where {N} = (v = SVector{N,Float64}(ntuple(_ -> x.q, Val(N))),)
x_deriv(::Wide, (; x)) = (q = 1.0,)
model() = Group(NamedTuple{ntuple(i -> Symbol(:w, i), 160)}(ntuple(_ -> Wide{64}(), 160)))
rss() = parse(Int, strip(read(`ps -o rss= -p $(getpid())`, String))) ÷ 1024
function one(frames)
    sim = Simulation(model(); Δt_frame = 1 // 1000)
    init!(sim); run!(sim; t_end = frames / 1000)
    nothing
end
