# The models of bench_pathsim.py in Redstone. Run from anywhere:
#   julia --startup-file=no --project=<Redstone.jl> bench_redstone.jl
const T0 = time_ns()
using Redstone, StaticArrays, LinearAlgebra, Printf
import Redstone: AbstractComponent, x_init, s_init, u_types, y_types, y_state, y_feedthrough, x_deriv, s_update
import Redstone: Absolute, Group, Simulation, RK4, BS3, init!, run!, step!, set, state, build, Model, frame!
@printf("load %.2f s\n", (time_ns() - T0) / 1e9)

struct Plant <: AbstractComponent; ω::Float64; ζ::Float64; end
x_init(::Plant) = (q = 0.0, v = 0.0)
u_types(::Plant) = Float64
y_types(::Plant) = Float64
y_state(::Plant, (; x)) = x.q
x_deriv(p::Plant, (; x, u)) = (q = x.v, v = -p.ω^2 * x.q - 2p.ζ * p.ω * x.v + u)
struct Gain <: AbstractComponent; k::Float64; end
u_types(::Gain) = Float64
y_types(::Gain) = Float64
x_init(::Gain) = nothing
y_feedthrough(g::Gain, (; u)) = g.k * u
struct Diff <: AbstractComponent end
x_init(::Diff) = nothing
u_types(::Diff) = (a = Float64, b = Float64)
y_types(::Diff) = Float64
y_feedthrough(::Diff, (; u)) = u.a - u.b

function loops(N)
    names = Symbol.(vcat(["p$i" for i in 1:N], ["c$i" for i in 1:N], ["s$i" for i in 1:N]))
    kids = NamedTuple{Tuple(names)}(Tuple(vcat([Plant(2.0, 0.1) for _ in 1:N], [Gain(4.0) for _ in 1:N], [Diff() for _ in 1:N])))
    wires = Tuple(vcat([["c$i/y" => "p$i/u", "s$i/y" => "c$i/u", "p$i/y" => "s$i/b"] for i in 1:N]...))
    Group(kids; local_wires = wires, input_wires = ("r" => Tuple("s$i/a" for i in 1:N),), output_wires = ("p1/y" => "y",))
end
function exact(t)
    A = [0.0 1.0; -8.0 -0.4]; c = A \ [0.0, 2.8]; exp(A * t) * c - c
end
best(f, n = 3) = minimum(f() for _ in 1:n)

function bench_loops(N, T)
    t = @elapsed begin
        sim = Simulation(loops(N); Δt_frame = 1//1000); init!(sim, set(u = (r = 0.7,)); log = false, trace = false); run!(sim; t_end = 0.002)
    end
    warm = @elapsed begin
        s = Simulation(loops(N); Δt_frame = 1//1000); init!(s, set(u = (r = 0.7,)); log = false, trace = false); run!(s; t_end = 0.002)
    end
    bare = best() do; init!(sim, set(u = (r = 0.7,)); log = false, trace = false); @elapsed run!(sim; t_end = T); end
    err = maximum(abs.(collect(values(state(sim, "p1"))) .- exact(T)))
    full = best() do; init!(sim, set(u = (r = 0.7,))); @elapsed run!(sim; t_end = T); end
    n = round(Int, 1000T)
    @printf("loops N=%4d comps=%4d first=%6.2f s rebuild=%7.2f ms per-step=%8.2f us (no log) %8.2f us (log and trace) per-comp-step=%6.1f ns x-realtime=%.0f err=%.1e\n",
        N, 3N, t, 1e3warm, 1e6bare / n, 1e6full / n, 1e9bare / n / 3N, T / bare, err)
end

struct PI <: AbstractComponent; kp::Float64; ki::Float64; end
s_init(::PI) = 0.0
u_types(::PI) = (ref = Float64, meas = Float64)
y_types(::PI) = Float64
y_feedthrough(c::PI, (; s, u)) = c.kp * (u.ref - u.meas) + s
s_update(c::PI, (; s, u, Δt)) = s + c.ki * Δt * (u.ref - u.meas)
function bench_hybrid()
    g = Group((plant = Plant(2.0, 0.3), ctl = PI(3.0, 2.0)); local_wires = ("ctl/y" => "plant/u", "plant/y" => "ctl/meas"),
        input_wires = ("ref" => "ctl/ref",), output_wires = ("plant/y" => "y",), sample_times = (ctl = Absolute(1//50),))
    t = @elapsed begin sim = Simulation(g; Δt_frame = 1//1000); init!(sim, set(u = (ref = 1.0,)); log = false, trace = false); run!(sim; t_end = 0.1); end
    b = best() do; init!(sim, set(u = (ref = 1.0,)); log = false, trace = false); @elapsed run!(sim; t_end = 10.0); end
    @printf("hybrid README loop: first=%.2f s per-step=%.2f us x(10)=%s\n", t, 1e6b / 1e4, state(sim, "plant"))
end

struct Heat{N} <: AbstractComponent end
x_init(::Heat{N}) where {N} = zeros(SVector{N, Float64})
y_types(::Heat) = Float64
y_state(::Heat, (; x)) = x[1]
x_deriv(::Heat{N}, (; x)) where {N} = SVector{N}(ntuple(i -> (i == 1 ? one(eltype(x)) : x[i-1]) - 2x[i] + (i == N ? zero(eltype(x)) : x[i+1]), Val(N)))
function bench_heat(n; steps = 2000)
    t = @elapsed begin sim = Simulation(Heat{n}(); Δt_frame = 1//10); init!(sim; log = false, trace = false); run!(sim; t_end = 0.2); end
    b = best() do; init!(sim; log = false, trace = false); @elapsed run!(sim; t_end = steps / 10); end
    @printf("heat n=%5d: first=%6.2f s per-step=%8.2f us x[1]=%.10f\n", n, t, 1e6b / steps, state(sim, "")[1])
end

struct VdP <: AbstractComponent; μ::Float64; end
x_init(::VdP) = (a = 2.0, b = 0.0)
y_types(::VdP) = Float64
y_state(::VdP, (; x)) = x.a
x_deriv(p::VdP, (; x)) = (a = x.b, b = p.μ * (1 - x.a^2) * x.b - x.a)
function bench_vdp(reltol, abstol)
    sim = Simulation(VdP(1000.0); Δt_frame = 1//1, h_min = 1//10^9, algorithm = BS3(; reltol, abstol))
    init!(sim; log = false, trace = false); run!(sim; t_end = 1.0)
    init!(sim; log = false, trace = false)
    b = @elapsed run!(sim; t_end = 2000.0)
    init!(sim; log = false, trace = false); run!(sim; t_end = 1000.0)
    @printf("vdp mu=1000 T=2000 BS3 reltol=%g: %.2f s  x1(T/2)=%.12f\n", reltol, b, state(sim, "").a)
end
if abspath(PROGRAM_FILE) == @__FILE__
    println("julia ", VERSION)
    for (N, T) in ((1, 10.0), (10, 10.0), (100, 10.0)); bench_loops(N, T); end
    bench_hybrid()
    for n in (10, 100, 400); bench_heat(n); end
    bench_vdp(1e-4, 1e-6)
end
