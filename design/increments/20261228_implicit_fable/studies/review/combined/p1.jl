using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging, Random
import Redstone: AbstractComponent, Model, Group, Deployment, Simulation, Absolute, Rodas5P, BS3, DP5, init!, step!, run!, restore!, checkpoint,
    x_init, s_init, m_init, u_types, y_types, y_state, y_feedthrough, x_deriv, s_update, drop_partials, ws_init, set, at, warnings, build, linearize,
    Library, Pinned, ServiceDual, FlowJacobian, flow_jacobian!, integrate_substep!, _factorize!, _solve!, _seconds, get_state, taps, state, signal, propose, end_point, start_point, attempt!
import Redstone.Library: Source, Freeze, FirstOrderLag, Constant
global_logger(NullLogger())
head(s) = println("\n=== ", s)
short(e) = first(replace(sprint(showerror, e), '\n' => ' '), 420)
trythis(f) = try f() catch e; "THROWS " * string(nameof(typeof(e))) * ": " * short(e) end
function integrate!(model, h); t = model.executor.clock.t + h; integrate_substep!(model, h, t, t); nothing end

head("P1 Source of a struct with Float64 fields, and of a parametric one")
struct Plain; a::Float64; b::Float64; end
struct Para{T}; a::T; b::T; end
struct Rd{V} <: AbstractComponent end
x_init(::Rd) = 0.0; u_types(::Rd{V}) where V = V; y_types(::Rd) = Float64; y_state(::Rd, (; x)) = x; x_deriv(::Rd, (; x, u)) = u.a - x
g1(V, f, R = V) = Group((; s = Source{V}(f), c = Rd{R}()); local_wires = ("s/y" => "c/u",))
println("plain, nominal build:  ", trythis(() -> (build(g1(Plain, t -> Plain(t, 1.0), Pinned{Plain})); "ok")))
println("plain, unpinned reader: ", trythis(() -> (build(g1(Plain, t -> Plain(t, 1.0))); "ok")))
println("plain, source alone:   ", trythis(() -> (build(Group((; s = Source{Plain}(t -> Plain(t, 1.0))))); "ok")))
println("plain alone, dropped in f: ", trythis(() -> (build(Group((; s = Source{Plain}(t -> Plain(drop_partials(t), 1.0)))); activations = (Float64, ServiceDual)); "ok")))
println("plain alone, linearize act: ", trythis(() -> (build(Group((; s = Source{Plain}(t -> Plain(t, 1.0)))); activations = (Float64, ServiceDual)); "ok")))
println("param, build + Dual:   ", trythis(() -> (build(g1(Para{Float64}, t -> Para(t, one(t))); activations = (Float64, ServiceDual)); "ok")))

head("P2 discrete outputs of a second stage reach the scratch; discrete pinned not warned")
struct D2 <: AbstractComponent end
s_init(::D2) = (n = 1,); u_types(::D2) = Float64; y_types(::D2) = (a = Float64, b = Float64)
y_state(::D2, (; s)) = (a = 1.0 * s.n,); y_feedthrough(::D2, (; s, u)) = (b = 10.0 * s.n + u,); s_update(::D2, (; s)) = (n = s.n + 1,)
struct C2 <: AbstractComponent end
x_init(::C2) = SVector(1.0, 2.0); u_types(::C2) = (a = Float64, b = Float64); y_types(::C2) = Float64; y_state(::C2, (; x)) = x[1]
x_deriv(::C2, (; x, u)) = SVector(u.a * x[2], u.b * x[1])
dep = Deployment(Group((; d = D2(), c = C2()); local_wires = ("c/y" => "d/u", "d/a" => "c/a", "d/b" => "c/b")); h_max = 1//10, Δt_base = 1//10, algorithm = Rodas5P())
m = Model(dep); init!(m); for _ in 1:3; step!(m); end
j = flow_jacobian!(m.stepper.jacobian, m.executor)
println(j.by_state, "  cells ", signal(m, "d", :a), " ", signal(m, "d", :b), "  warnings ", warnings(dep))

head("P3 a flow with a memory: an attempt 2 whose Jacobian is of an earlier substep")
mutable struct Mem; calls::Int; bad_at::Int; passes::Vector{Any}; end
struct Warm <: AbstractComponent; mem::Mem; end
x_init(::Warm) = 1.0; y_types(::Warm) = Float64; y_state(::Warm, (; x)) = x
function x_deriv(c::Warm, (; x, t))
    if x isa Float64
        c.mem.calls += 1
        c.mem.calls == c.mem.bad_at && return NaN
    else push!(c.mem.passes, (_seconds(t))) end
    -(1 + 100t) * x
end
mem = Mem(0, typemax(Int), Any[])
m = Model(Group((; c = Warm(mem))); h_max = 1, h_min = 1//10^9, algorithm = Rodas5P(1e6, 1e6)); init!(m)
integrate!(m, 0.01); println("after step 1 J = ", m.stepper.jacobian.by_state, " passes at ", mem.passes)
m.executor.clock.t = 0.5; mem.bad_at = mem.calls + 1; empty!(mem.passes)
integrate!(m, 0.01); println("step at t=0.5: attempt ", m.executor.cursor.attempt, " J used = ", m.stepper.jacobian.by_state, " should be -51; passes ", mem.passes)

head("P4 the partials of a run are the derivative of the steps as taken: user tags, nested scalars, rejections")
struct UT end; struct UA end; struct UB end
struct NL{N} <: AbstractComponent; x0::SVector{N,Float64}; end
x_init(c::NL) = c.x0; u_types(::NL) = (p = Float64,); y_types(::NL) = Float64; y_state(::NL, (; x)) = x[1]
function x_deriv(c::NL{N}, (; x, u, t)) where N
    SVector(ntuple(i -> i == 1 ? -1e3 * (x[1] - sin(x[2]) - u.p * cos(3t)) - 50x[1]^3 : -x[i] * (1 + x[mod1(i+1, N)]^2) + u.p * x[mod1(i-1, N)] * sin(t), Val(N)))
end
nl(N) = Group((; c = NL{N}(SVector(ntuple(i -> 0.3 + 0.1i, N))), l = FirstOrderLag(; τ = 0.01), s = Source(t -> sin(5t)), f = Freeze{Float64}());
    input_wires = ("p" => "c/p",), local_wires = ("s/y" => "l/u", "c/y" => "f/u"))
function runat(T, N, seedx, p; hs = nothing, t_end = 0.4)
    model = Model(nl(N), T; h_max = 1, algorithm = hs === nothing ? Rodas5P(1e-5, 1e-8) : Rodas5P(1e30, 1e30))
    init!(model, set(u = (; p)))
    model.executor.xbuf[2] = seedx; model.fresh = false
    taken = Float64[]
    if hs === nothing
        n_rej = 0
        while _seconds(model.executor.clock.t) < t_end
            t = _seconds(model.executor.clock.t); step!(model); push!(taken, _seconds(model.executor.clock.t) - t); n_rej += model.executor.cursor.attempt > 1
        end
    else
        for h in hs; integrate!(model, T(h)); end
    end
    copy(model.executor.xbuf), taken
end
for N in (3, 10)
    U = ForwardDiff.Dual{UT,Float64,2}
    x0 = 0.5
    mk(T, v, ps...) = T(v, ForwardDiff.Partials(ps))
    xs, hs = runat(U, N, mk(U, x0, 1.0, 0.0), mk(U, 0.8, 0.0, 1.0))
    xf, hf = runat(Float64, N, x0, 0.8)
    vals = maximum(abs, ForwardDiff.value.(xs) .- xf)
    fd(δx, δp) = (runat(Float64, N, x0 + δx, 0.8 + δp; hs)[1] - runat(Float64, N, x0 - δx, 0.8 - δp; hs)[1]) / (2max(δx, δp))
    e1 = maximum(abs, ForwardDiff.partials.(xs, 1) .- fd(1e-5, 0.0)); e2 = maximum(abs, ForwardDiff.partials.(xs, 2) .- fd(0.0, 1e-5))
    println("N=$N steps $(length(hs)) same steps $(hs == hf) values off $vals; partials off $e1 (of $(maximum(abs, ForwardDiff.partials.(xs,1)))), $e2")
    V = ForwardDiff.Dual{UA,ForwardDiff.Dual{UB,Float64,1},1}
    inner(v, a) = ForwardDiff.Dual{UB}(v, a)
    seedx = ForwardDiff.Dual{UA}(inner(x0, 1.0), inner(1.0, 0.0))
    xn, hn = runat(V, N, seedx, V(0.8))
    second = [ForwardDiff.partials(ForwardDiff.partials(x, 1), 1) for x in xn]
    U1 = ForwardDiff.Dual{UT,Float64,1}
    g(δ) = ForwardDiff.partials.(runat(U1, N, mk(U1, x0 + δ, 1.0), U1(0.8); hs)[1], 1)
    fd2 = (g(1e-5) - g(-1e-5)) / 2e-5
    println("   nested: same steps $(hn == hs), second derivative off $(maximum(abs, second .- fd2)) of $(maximum(abs, fd2))")
end

head("P5 factorization at tiny, zero, infinite pivots")
rng = MersenneTwister(1)
function resid(A, b)
    n = size(A, 1); S = copy(A); p = zeros(Int, n); x = copy(b); _factorize!(S, p); _solve!(x, S, p); x
end
let worst = 0.0
    for _ in 1:3000
        n = rand(rng, 1:12); A = randn(rng, n, n) .* 10.0 .^ rand(rng, -6:6, n, n); A[rand(rng, n, n) .< 0.5] .= 0.0
        b = randn(rng, n); x = resid(A, b); ref = try big.(A) \ big.(b) catch; nothing end
        (ref === nothing || !all(isfinite, ref)) && continue
        lp = try lu(A) \ b catch; continue end
        e = maximum(abs, x .- ref) / max(maximum(abs, ref), 1e-300); el = maximum(abs, lp .- ref) / max(maximum(abs, ref), 1e-300)
        worst = max(worst, e / max(el, 1e-16))
    end
    println("worst error against LAPACK's own error: ", worst)
end
for (name, A) in ("tiny 5e-324" => [5e-324 1.0; 0.0 1.0], "tiny pivot, col below 0, coupling" => [1e-310 1.0; 0.0 1.0], "tiny whole column" => [1e-310 1.0; 1e-311 1.0],
                  "Inf pivot" => [Inf 1.0; 1.0 1.0], "Inf pivot, two Inf" => [Inf 1.0; Inf 1.0], "huge" => [1e308 1e308; 1e308 -1e308], "overflow in elimination" => [1.0 1e300; 1e10 1.0],
                  "NaN diagonal" => [NaN 1.0; 1.0 2.0])
    println(rpad(name, 36), resid(A, [1.0, 1.0]))
end

head("P6 the text of a Jacobian phase in a later attempt")
println(filter(m -> occursin("CursorFrame", string(m.sig)), collect(methods(Redstone._phase_text))))

head("P7 Freeze of an array at a Dual, and nested")
fz = Group((; s = Source{SVector{2,Float64}}(t -> SVector(sin(t), cos(t))), f = Freeze{SVector{2,Float64}}()); local_wires = ("s/y" => "f/u",))
println(trythis(() -> (build(fz; activations = (Float64, ServiceDual, ForwardDiff.Dual{UT,ServiceDual,2})); "ok")))
