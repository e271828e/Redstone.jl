# The three steps on values the suite does not hold, both paths, each home.
module P3
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/condition_entry_review_probes/common.jl")
@enum RGear rup = 1 rdown = 2
dd(v, slot = 1) = ForwardDiff.Dual{Nothing}(v, ntuple(i -> Float64(i == slot), 8)...)
struct Outer{T}
    p::RPose{T}
    w::T
end
probe_value(::Type{Outer{T}}) where {T} = Outer(probe_value(RPose{T}), zero(T))
struct Tagged{N,T}
    v::SVector{N,T}
end
probe_value(::Type{Tagged{N,T}}) where {N,T} = Tagged(zero(SVector{N,T}))
struct Boxed{A}
    v::A
end
probe_value(::Type{Boxed{A}}) where {A} = Boxed(zero(A))
struct Sym{S,T}
    v::T
end
probe_value(::Type{Sym{S,T}}) where {S,T} = Sym{S,T}(zero(T))
# a pinned root input consumer
struct RPin{P} <: AbstractComponent end
u_types(::RPin{P}) where {P} = (k = Pinned{P},)
x_init(::RPin) = (x = 0.0,)
y_types(::RPin) = (y = Float64,)
y_state(::RPin, (; x)) = (y = x.x,)
x_deriv(::RPin, _) = (x = 0.0,)
# a bare state and a bare discrete store
struct RBareX <: AbstractComponent end
x_init(::RBareX) = SVector(0.0, 1.0)
y_types(::RBareX) = (y = Float64,)
y_state(::RBareX, (; x)) = (y = x[1],)
x_deriv(::RBareX, (; x)) = x
struct RBareS{V} <: AbstractComponent
    v::V
end
s_init(c::RBareS) = c.v
y_types(::RBareS) = (y = Float64,)
y_state(::RBareS, _) = (y = 1.0,)
s_update(::RBareS, (; s)) = s

function run_case(label, world, trees, homes_fn)
    for T in (Float64, D8), (home, tree) in pairs(trees)
        r = rboth(world, tree, T, home)
        report("$label [$home @ $(T === Float64 ? "F64" : "D8")]", r)
    end
end

d1 = dd(2.0)
# 1. Tuple and NamedTuple mixing a decision and a constant
run_case("Tuple (d,1.0) into (0.0,0.0)", rworld((0.0, 0.0), SVector(0.0, 0.0)), rhomes((d1, 1.0)), nothing)
run_case("Tuple (1, 2.0) const into (0.0,0.0)", rworld((0.0, 0.0)), rhomes((1, 2.0)), nothing)
run_case("NT (a=d,b=1.0)", rworld((a = 0.0, b = 0.0)), rhomes((a = d1, b = 1.0), (d1, 1.0)), nothing)
run_case("NT reordered (b=1.0,a=2.0)", rworld((a = 0.0, b = 0.0)), rhomes((b = 1.0, a = 2.0), [1.0, 2.0]), nothing)
run_case("NT reordered (b=1.0,a=d)", rworld((a = 0.0, b = 0.0)), rhomes((b = 1.0, a = d1), [1.0, d1]), nothing)
run_case("NT int (a=1,b=2.0)", rworld((a = 0.0, b = 0.0)), rhomes((a = 1, b = 2.0), (1, 2)), nothing)
# 2. nested parametric struct
pose = RPose(SVector(0.1, 0.2, 0.3), SMatrix{2,2}(1.0, 2.0, 3.0, 4.0))
run_case("Outer{Float64} const", rworld(Outer(pose, 0.5)), rhomes(Outer(pose, 0.5), SVector(1.0, 2.0)), nothing)
run_case("Outer mixed {Pose{Float64}, w=d} (no such type)", rworld(Outer(pose, 0.5)), (u = set(u = (in = (p = pose, w = d1),)),), nothing)
# 3. struct with non-scalar type parameter
run_case("Tagged{2,Float64}", rworld(Tagged(SVector(1.0, 2.0))), rhomes(Tagged(SVector(3.0, 4.0)), SVector(1.0, 2.0)), nothing)
run_case("Tagged{2,Float64} <- Tagged{2,Int}", rworld(Tagged(SVector(1.0, 2.0))), rhomes(Tagged(SVector(3, 4)), SVector(1, 2)), nothing)
run_case("Boxed{SVector{2,F64}} const", rworld(Boxed(SVector(1.0, 2.0))), rhomes(Boxed(SVector(3.0, 4.0))), nothing)
run_case("Boxed{SVector{2,F64}} <- Boxed{SVector{2,D8}}", rworld(Boxed(SVector(1.0, 2.0))), rhomes(Boxed(SVector(d1, 4.0)), SVector(d1, 4.0)), nothing)
run_case("Sym{:a,F64} const", rworld(Sym{:a,Float64}(1.0)), rhomes(Sym{:a,Float64}(2.0), SVector(1.0, 2.0)), nothing)
run_case("Sym{:a,F64} <- Sym{:b,F64}", rworld(Sym{:a,Float64}(1.0)), rhomes(Sym{:b,Float64}(2.0), SVector(1.0, 2.0)), nothing)
# 4. pinned root input
pinw(P, v) = Group((; c = RPin{P}()); input_wires = ("in" => "c/k",))
for (label, P, v) in (("Pinned F64 <- 1.0", Float64, 1.0), ("Pinned F64 <- 1", Float64, 1),
                      ("Pinned F64 <- d", Float64, d1), ("Pinned SV <- SV", SVector{2,Float64}, SVector(1.0, 2.0)),
                      ("Pinned SV <- [1,2]", SVector{2,Float64}, [1, 2]), ("Pinned SV <- SV(d)", SVector{2,Float64}, SVector(d1, 1.0)))
    run_case(label, pinw(P, v), (u = set(u = (in = v,)),), nothing)
end
# 5. SMatrix
sm = SMatrix{2,2}(1.0, 2.0, 3.0, 4.0)
run_case("SMatrix <- SMatrix", rworld(sm, sm), rhomes(SMatrix{2,2}(5.0, 6.0, 7.0, 8.0)), nothing)
run_case("SMatrix <- Matrix{Int}", rworld(sm, sm), rhomes([1 2; 3 4]), nothing)
run_case("SMatrix <- Matrix{Dual}", rworld(sm, sm), rhomes([d1 2.0; 3.0 4.0]), nothing)
run_case("SMatrix <- SMatrix{Dual} mixed", rworld(sm, sm), rhomes(SMatrix{2,2}(d1, 2.0, 3.0, 4.0)), nothing)
# 6. enum, Bool, Int
run_case("enum <- enum", rworld(rup, 0.0), rhomes(rdown, 1.0), nothing)
run_case("enum <- 2", rworld(rup, 0.0), rhomes(2, 1), nothing)
run_case("Bool <- true", rworld(false, 0.0), rhomes(true, 1.0), nothing)
run_case("Bool <- 1", rworld(false, 0.0), rhomes(1, 1), nothing)
run_case("Bool <- 2", rworld(false, 0.0), rhomes(2, 2), nothing)
run_case("Bool <- d", rworld(false, 0.0), rhomes(d1, d1), nothing)
run_case("Int <- 3", rworld(0, 0.0), rhomes(3, 3), nothing)
run_case("Int <- 3.0", rworld(0, 0.0), rhomes(3.0, 3.0), nothing)
run_case("Int <- 1.5", rworld(0, 0.0), rhomes(1.5, 1.5), nothing)
run_case("Int <- d", rworld(0, 0.0), rhomes(d1, d1), nothing)
run_case("F64 <- 1//2", rworld(0.0, 0.0), rhomes(1 // 2, 1 // 2), nothing)
run_case("F64 <- Float32", rworld(0.0, 0.0), rhomes(1.5f0, 1.5f0), nothing)
run_case("F64 <- big", rworld(0.0, 0.0), rhomes(big(1.5), big(1.5)), nothing)
run_case("F64 <- true", rworld(0.0, 0.0), rhomes(true, true), nothing)
# 7. bare stores
bx = Group((; c = RBareX()))
for (label, v) in (("bare x <- SV", SVector(3.0, 4.0)), ("bare x <- [1,2]", [1, 2]), ("bare x <- (d,1.0)", (d1, 1.0)))
    run_case(label, bx, (x = at("c", set(x = v)),), nothing)
end
for (label, v0, v) in (("bare s Int <- 3", 0, 3), ("bare s Int <- 1.5", 0, 1.5), ("bare s F64 <- 1", 0.0, 1),
                       ("bare s RPose <- RPose", pose, pose), ("bare s F64 <- d", 0.0, d1))
    run_case(label, Group((; d = RBareS(v0))), (s = at("d", set(s = v)),), nothing)
end
# 8. entries under a deeper `at` prefix
nested = Group((; g = rworld(0.0)); input_wires = ("in" => "g/in",))
for (label, tree) in (("nested at x <- [1,2]", at("g", at("c", set(x = (p = [1, 2],))))),
                      ("nested at m <- 1", at("g/c", set(m = (q = 1,)))),
                      ("nested at s <- 1.5", at("g", at("d", set(s = (p = 1.5,))))))
    for T in (Float64, D8)
        r = map((:dynamic, :specialized)) do way
            try
                model = Model(nested, T; Δt_frame = 1//10, Δt_base = 1//10)
                b = model.deployment.build
                way === :dynamic ? apply!(model.exec, resolve_condition(tree, b, T)) :
                                   apply!(model.exec, compile_plan(tree, b, T), tree)
                occursin("x", label) ? state(model, "g/c").p : occursin(" m", label) ? modes(model, "g/c").q :
                                       state(model, "g/d").p
            catch err
                err
            end
        end
        report("$label @ $(T === Float64 ? "F64" : "D8")", r)
    end
end
end
