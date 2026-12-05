# Where the condition entry's compile latency goes. One fresh process per run,
# from a worktree root:
#   julia --startup-file=no --project=test p_latency.jl <variant> <mode>
# mode static:  compile_plan of shape 1, its first apply!, then shape 2 (new leaf
#               type triples) and shape 3 (shape 1's triples, another tree type)
# mode dynamic: resolve_condition of the same three shapes, the path init! and
#               `about` take
# mode attr:    the step functions alone on shape 1's triples, then compile_plan,
#               then the count of compiled specializations (the tip only)
# Shapes 1 and 3 use only names the parent 3baf7938 also defines.
variant, mode = ARGS[1], ARGS[2]
t_load = @elapsed using Redstone, StaticArrays, ForwardDiff
import Redstone: compile_plan, apply!, resolve_condition, AbstractComponent, x_init, m_init,
    s_init, u_types, y_types, y_state, x_deriv, s_update, probe_value, Group, Model, set, at,
    combine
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
shape1(a, c) = combine(set(u = (k = SVector(a, c), w = a)),
                       at("c", set(x = (p = SVector(a, c), q = 2.0), m = (g = 1.0,))),
                       at("d", set(s = (n = 3.0, c = 4))))
# constants of other types: an SVector of Float64 for the struct, Ints for Float64 leaves
shape2(a, c) = combine(set(u = (k = SVector(1.0, 2.0), w = 3)),
                       at("c", set(x = (p = SVector(a, c), q = a), m = (h = 0,))),
                       at("d", set(s = (c = 2,))))
# shape 1's leaf types, nested and ordered otherwise
shape3(a, c) = combine(at("d", set(s = (c = 4, n = 3.0))),
                       at("c", set(m = (g = 1.0,), x = (q = 2.0, p = SVector(a, c)))),
                       set(u = (w = a, k = SVector(a, c))))
r(t) = round(t * 1e3, digits = 1)
if mode == "static"
    t1 = @elapsed (plan = compile_plan(shape1(d1, d2), b, D))
    ta = @elapsed apply!(model.exec, plan, shape1(d2, d1))
    t2 = @elapsed compile_plan(shape2(d1, d2), b, D)
    t3 = @elapsed compile_plan(shape3(d1, d2), b, D)
    println("$variant static load=$(r(t_load)) shape1=$(r(t1)) apply1=$(r(ta)) shape2=$(r(t2)) shape3=$(r(t3))")
elseif mode == "dynamic"
    t1 = @elapsed resolve_condition(shape1(d1, d2), b, D)
    t2 = @elapsed resolve_condition(shape2(d1, d2), b, D)
    t3 = @elapsed resolve_condition(shape3(d1, d2), b, D)
    t1b = @elapsed resolve_condition(shape1(d2, d1), b, D)
    println("$variant dynamic load=$(r(t_load)) shape1=$(r(t1)) shape2=$(r(t2)) shape3=$(r(t3)) shape1_again=$(r(t1b))")
elseif mode == "attr"
    import Redstone: _carries, _accepts, _conversion_target, _converted, _seeded_into_pinned
    # (cell type at D, declared type, authored value type) for shape 1's seven leaves
    triples = ((LPair{D}, LPair{Float64}, SVector{2,D}), (D, Float64, D),
               (SVector{2,D}, SVector{2,Float64}, SVector{2,D}), (D, Float64, Float64),
               (Float64, Float64, Float64), (Float64, Float64, Float64), (Int, Int, Int))
    tc = @elapsed foreach(((P, Dd, V),) -> _carries(V, ForwardDiff.Dual), triples)
    tk = @elapsed foreach(((P, Dd, V),) -> _accepts(P, V, D), triples)
    tt = @elapsed foreach(((P, Dd, V),) -> _conversion_target(P, Dd, V, D), triples)
    t1 = @elapsed compile_plan(shape1(d1, d2), b, D)
    nspec(f) = sum(m -> count(!isnothing, Base.specializations(m)), methods(f); init = 0)
    counts = join(("$(nameof(f))=$(nspec(f))" for f in (_carries, Redstone._parameter_carries,
                   _accepts, _conversion_target, _converted, _seeded_into_pinned)), " ")
    println("$variant attr carries=$(r(tc)) accepts=$(r(tk)) target_after=$(r(tt)) shape1_after=$(r(t1)) | specializations: $counts")
end
