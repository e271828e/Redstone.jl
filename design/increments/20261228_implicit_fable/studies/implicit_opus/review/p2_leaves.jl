# P2: the copies for every kind of leaf, at Float64 and ServiceDual, against central differences and the source cells.
using Test
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_opus/test/repl.jl"); include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_opus/test/utils.jl")
import Redstone: Rodas5P, ServiceDual, _evaluate_jacobian!, gather_cell, evaluate!, Pinned, StopFlag, NO_STOP, Model, init!, step!, set, _leaf_slots
@enum Gear::Int8 P N D
struct Attitude{T}; q::SVector{4,T}; ok::Bool; w::T; end
struct Mixed{T}; a::Bool; v::SVector{3,T}; n::Int; att::Attitude{T}; g::Gear; f::Float32; r::Rational{Int}; tail::T; end
Redstone.probe_value(::Type{Mixed{Float64}}) = Mixed(true, SVector(1.0,1.0,1.0), 1, Attitude(SVector(1.0,0,0,0), true, 1.0), P, 1f0, 1//1, 1.0)
struct Src <: AbstractComponent end       # discrete, one structured port and three plain ones
s_init(::Src) = (k = 0,)
y_types(::Src) = (m = Mixed{Float64}, z = NTuple{2,Float64}, stop = StopFlag, e = Gear)
y_state(::Src, (; s)) = (k = s.k; (m = Mixed(isodd(k), SVector(1.0,2.0,3.0) .+ k, 3+k, Attitude(SVector(.1,.2,.3,.4) .* k, iseven(k), 7.0+k), Gear(k%3), Float32(1.5k), (2k+1)//3, 11.0k), z = (k+0.5, k-0.5), stop = NO_STOP, e = Gear((k+1)%3)))
s_update(::Src, (; s)) = (k = s.k + 1,)
struct Sink <: AbstractComponent end
x_init(::Sink) = SVector(ntuple(i -> 0.1i, 9))
u_types(::Sink) = (m = Mixed{Float64}, z = NTuple{2,Float64}, e = Gear, rm = Mixed{Float64}, rp = Pinned{SVector{2,Float64}}, flag = StopFlag)
y_types(::Sink) = (x1 = Float64,)
y_state(::Sink, (; x)) = (x1 = x[1],)
function mix(m, x)
    (m.a ? 2 : 1) * m.v[1]*x[1] + m.v[2]*x[2]^2 + m.v[3]*x[3]*x[4] + m.n*x[5] + m.att.q[4]*x[6]*x[1] + (m.att.ok ? 1 : 3)*m.att.w*x[7] + Int(m.g)*x[8]^2 + m.f*x[9] + m.r*x[2] + m.tail*x[9]*x[3] + m.att.q[1]*m.att.q[2]*m.att.q[3]*x[5]^2
end
x_deriv(::Sink, (; x, u, t)) = (a = mix(u.m, x)*sin(t); b = mix(u.rm, x)*cos(t); c = u.z[1]*x[1]+u.z[2]*x[9]^2+Int(u.e)*x[4]+u.rp[1]*x[2]+u.rp[2]*x[3]*t + (u.flag === NO_STOP ? x[7] : zero(x[7]));
    SVector(ntuple(i -> a/i + b*i/9 - c + i*x[i], Val(9))))
root = Group((; src = Src(), sink = Sink()); local_wires = ("src/m"=>"sink/m","src/z"=>"sink/z","src/e"=>"sink/e","src/stop"=>"sink/flag"), input_wires = ("rm"=>"sink/rm","rp"=>"sink/rp"), sample_times = (src = Absolute(1//8),))
rm(T) = Mixed{T}(true, SVector{3,T}(4,5,6), 9, Attitude{T}(SVector{4,T}(.5,.6,.7,.8), true, T(8)), D, 2.5f0, 7//3, T(13))
fdval(x) = x isa ForwardDiff.Dual ? fdval(ForwardDiff.value(x)) : x
for T in (Float64, ServiceDual)
    m = Model(root, T; h_max = 1//8, algorithm = Rodas5P()); init!(m, set(u = (rm = rm(T), rp = SVector(1.25, -2.5))))
    T === Float64 && for _ in 1:12; step!(m); end
    T === Float64 || step!(m)
    J = m.stepper.jacobian; ex = m.executor; dx = copy(ex.ẋbuf); x0 = copy(ex.xbuf); t0 = ex.clock.t
    _evaluate_jacobian!(J, m)
    @testset "copies $T" begin
        for (key, addr) in ex.act.layout.addr
            (isempty(first(key)) || first(key) == "src") || continue
            a, b = Redstone._leaf_values(gather_cell(ex.table, addr)), Redstone._leaf_values(gather_cell(J.executor.table, J.executor.act.layout.addr[key]))
            @test length(a) == length(b) && all(isequal(fdval(p), fdval(q)) for (p, q) in zip(a, b))
        end
        fl(x, t) = (copyto!(ex.xbuf, x); ex.clock.t = t; m.fresh = false; evaluate!(ex); fdval.(ex.ẋbuf))
        δ = 1e-6
        fd = reduce(hcat, [(fl([x0[i] + (i==j)*δ for i in 1:9], t0) - fl([x0[i] - (i==j)*δ for i in 1:9], t0)) / 2δ for j in 1:9])
        @test fdval.(J.by_state) ≈ fd rtol = 1e-7
        @test fdval.(J.by_time) ≈ (fl(x0, t0 + δ) - fl(x0, t0 - δ)) / 2δ rtol = 1e-7
        fl(x0, t0)
        step!(m); step!(m)
        @test allocated_bytes(step!, m) == 0
    end
    println(T === Float64 ? "Float64" : "Dual", " copy groups: ", [(eltype(c.source), length(c.from)) for c in J.held])
end
