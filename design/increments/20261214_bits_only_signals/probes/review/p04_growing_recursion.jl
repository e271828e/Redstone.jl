# A struct whose field holds its own type name at a growing parameter: the
# `:recursive` guard compares by `===`, so the walk never meets a repeat.
using Redstone
import Redstone: AbstractComponent, x_init, y_types, y_feedthrough, Group, build
struct G{T}; x::Float64; g::G{Tuple{T}}; G{T}(x) where {T} = new{T}(x); end
struct GEmit <: AbstractComponent end
x_init(::GEmit) = nothing
y_types(::GEmit) = (o = G{Float64},)
y_feedthrough(::GEmit, _) = (o = G{Float64}(1.0),)
t0 = time()
println("building"); flush(stdout)
r = try build(Group((; a = GEmit()))) catch e; e end
println("result after ", round(time() - t0; digits = 1), " s: ", typeof(r)); flush(stdout)
r isa Exception && println(sprint(showerror, r)[1:min(end, 600)])
