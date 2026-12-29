# A continuous component whose workspace math is BLAS at Float64 and generic at the Dual (§9.4).
include("common.jl")
import Redstone: ws_init
struct Dense{N} <: AbstractComponent; A::Matrix{Float64}; B::Matrix{Float64}; end
Dense(N, r) = Dense{N}(-r * Matrix(1.0I, N, N) .+ 0.1, fill(0.01, r > 0 ? 64 : 1, 64))
x_init(::Dense{N}) where {N} = SVector{N}(ones(N)); y_types(::Dense{N}) where {N} = SVector{N,Float64}; y_state(::Dense, (; x)) = x
ws_init(::Dense{N}, ::Type{T}) where {N,T} = (v = zeros(T, N), y = zeros(T, N), P = zeros(T, 64, 64), Q = zeros(T, 64, 64))
function x_deriv(c::Dense{N}, (; x, ws)) where {N}
    ws.v .= x; mul!(ws.y, c.A, ws.v)
    ws.P .= ws.v[1]; mul!(ws.Q, ws.P, c.B')          # a 64×64 product, as a filter or a flexible body has
    SVector{N}(ws.y) .+ 1e-9 * ws.Q[1]
end
ns(f) = (f(); minimum((t = time_ns(); for _ in 1:20; f(); end; (time_ns() - t) / 20) for _ in 1:200))
m = Model(Group((; c = Dense(8, 1e4))); Δt_base = 1//100, h_max = 1//100, algorithm = Rodas5P()); init!(m); fly!(m, 0.1)
e, s = m.executor, m.stepper.jacobian.scratch
state_jacobian!(m.stepper.jacobian, e); evaluate!(m)
f() = evaluate!(m); g() = evaluate!(s)
f(); g()
println("evaluation at Float64 ", round(ns(f)), " ns, ", @allocated(f()), " B; at ServiceDual ", round(ns(g)), " ns, ", @allocated(g()), " B")
st() = step!(m); st(); st(); println("a step under Rodas5P allocates ", @allocated(st()), " B")
