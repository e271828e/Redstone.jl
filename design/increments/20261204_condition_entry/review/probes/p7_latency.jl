# Compile latency of compile_plan and the first specialized apply!, in a fresh
# process. Run from a worktree root, once per process:
#   julia --startup-file=no --project=test p7_latency.jl
# Uses only names both 3baf7938 and 81f69487 define.
t_load = @elapsed using Redstone, StaticArrays, ForwardDiff
import Redstone: compile_plan, apply!, AbstractComponent, x_init, m_init, s_init, u_types, y_types,
    y_state, x_deriv, s_update, probe_value, Group, Model, set, at, combine
struct LPair{T} <: FieldVector{2,T}
    a::T
    b::T
end
probe_value(::Type{LPair{Float64}}) = LPair{Float64}(1.0, 0.0)
struct LHeld <: AbstractComponent end
x_init(::LHeld) = (p = SVector(0.0, 0.0), q = 0.0)
m_init(::LHeld) = (g = 0.0, h = 1.0)
u_types(::LHeld) = (k = LPair{Float64}, w = Float64)
y_types(::LHeld) = (y = Float64,)
y_state(::LHeld, _) = (y = 1.0,)
x_deriv(::LHeld, (; x)) = (p = x.p, q = x.q)
struct LStore <: AbstractComponent end
s_init(::LStore) = (n = 0.0, c = 0)
y_types(::LStore) = (y = Float64,)
y_state(::LStore, _) = (y = 1.0,)
s_update(::LStore, (; s)) = s
const D = ForwardDiff.Dual{Nothing,Float64,2}
world = Group((; c = LHeld(), d = LStore()); input_wires = ("k" => "c/k", "w" => "c/w"))
model = Model(world, D; Δt_frame = 1//10, Δt_base = 1//10)
b = model.deployment.build
d1 = ForwardDiff.Dual{Nothing}(1.0, 1.0, 0.0); d2 = ForwardDiff.Dual{Nothing}(0.5, 0.0, 1.0)
tree(a, c) = combine(set(u = (k = SVector(a, c), w = a)),
                     at("c", set(x = (p = SVector(a, c), q = 2.0), m = (g = 1.0,))),
                     at("d", set(s = (n = 3.0, c = 4))))
t0 = tree(d1, d2)
t_compile = @elapsed (plan = compile_plan(t0, b, D))
t_apply = @elapsed apply!(model.exec, plan, tree(d2, d1))
t_apply2 = @elapsed apply!(model.exec, plan, tree(d1, d1))
println("load=", round(t_load, digits = 3), " compile_plan=", round(t_compile, digits = 4),
        " first_apply=", round(t_apply, digits = 4), " second_apply=", round(t_apply2 * 1e6, digits = 2), "us")
