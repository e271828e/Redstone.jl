# P3: paths that write state at a standing clock, services beside a run, odd models.
using Test
include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_opus/test/repl.jl"); include("/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_opus/test/utils.jl")
import Redstone: Rodas5P, ServiceDual, linearize, taps, trim!, TrimProblem, overlay!, checkpoint, restore!, replay!, trace, StepError, get_deriv, get_input, get_state, get_output, latest, evaluate!, StepHooks, x_projection
const A = Rodas5P(reltol = 1e-6, abstol = 1e-9)
# a stiff loop with a unit vector state projected each boundary, an input, a mode event that also resets, and a workspace
struct Rig <: AbstractComponent end
x_init(::Rig) = (q = SVector(1.0, 0.0), f = 0.0, z = 0.0)
m_init(::Rig) = (n = 0, up = true)
u_types(::Rig) = (r = Float64,)
y_types(::Rig) = (z = Float64, c = Float64)
Redstone.ws_init(::Rig, ::Type{T}) where {T} = (buf = zeros(T, 3),)
y_state(::Rig, (; x, ws)) = (ws.buf[1] = x.q[1] * x.q[2]; (z = x.z, c = x.q[1]))
x_deriv(::Rig, (; x, u, m, ws, t)) = (ws.buf[2] = ws.buf[1] + x.f; w = m.up ? 1.0 : -2.0; (q = w * SVector(-x.q[2], x.q[1]), f = 1e4 * (u.r * cos(t) - x.f) + ws.buf[2], z = x.f - 0.1x.z))
Redstone.x_projection(::Rig, x) = (q = x.q / sqrt(x.q[1]^2 + x.q[2]^2), f = x.f, z = x.z)
state_events(::Rig) = (hit = StateEvent((_, (; x)) -> x.z - 0.4, (_, (; x, m)) -> (x = (q = x.q, f = -x.f, z = 0.0), m = (n = m.n + 1, up = !m.up)); localized = true),)
root() = Group((; r = Rig(), k = TickCounter()); input_wires = ("in" => "r/r",), sample_times = (; k = Absolute(1//5)))
fresh(; kw...) = (s = Simulation(root(); h_max = 1, algorithm = A, kw...); init!(s, set(u = (in = 1.0,))); s)
ref = (s = Simulation(root(); h_max = 1//40_000); init!(s, set(u = (in = 1.0,))); run!(s; t_end = 3.0); s)
@testset "paths" begin
    s = fresh(); run!(s; t_end = 3.0)
    println("events ", modes(s, "r"), " ref ", modes(ref, "r"), "\n  ", state(s, "r"), "\n  ", state(ref, "r"), "\n  steps ", length(series(s, reads()).t))
    @test modes(s, "r") == modes(ref, "r")
    @test collect(Iterators.flatten(state(s, "r"))) ≈ collect(Iterators.flatten(state(ref, "r"))) atol = 1e-5
    # linearize and trim-free queries between steps change no bit
    a, b = fresh(), fresh()
    T = taps(x = (f = get_state("r", :f), z = get_state("r", :z)), u = (in = get_input("", :in),), y = (z = get_output("r", :z),))
    for i in 1:40; step!(a); i % 3 == 0 && linearize(a, T); step!(b); end
    @test a.model.executor.xbuf == b.model.executor.xbuf
    L = linearize(a, T); J = a.model.stepper.jacobian
    # overlay at a standing clock right after init! and mid run, against a sim restored from the checkpoint after it
    for n in (0, 7)
        a = fresh(); foreach(_ -> step!(a), 1:n)
        overlay!(a, at("r", set(x = (z = 0.1,), m = (up = false,))))
        cp = checkpoint(a); b = Simulation(root(); h_max = 1, algorithm = A); restore!(b, cp)
        for _ in 1:20; step!(a); step!(b); end
        @test a.model.executor.xbuf == b.model.executor.xbuf
    end
    # init! again over a used sim, at the same clock and other values
    a = fresh(); step!(a); init!(a, set(u = (in = -3.0,))); step!(a)
    b = Simulation(root(); h_max = 1, algorithm = A); init!(b, set(u = (in = -3.0,))); step!(b)
    @test a.model.executor.xbuf == b.model.executor.xbuf
    # stage before the first step, replay, restore at a t*
    a = fresh(); stage!(a, "in" => 2.0); step!(a; t_until = 0.7); stage!(a, "in" => -1.0); step!(a; t_until = 2.0)
    c = Simulation(root(); h_max = 1, algorithm = A); replay!(c, trace(a)); run!(c)
    @test c.model.executor.xbuf == a.model.executor.xbuf
    # a failed step, then restore onto the same model at the same clock
end
struct Fn2{F} <: AbstractComponent; f::F; end
x_init(::Fn2) = 1.0; y_types(::Fn2) = Float64; y_state(::Fn2, (; x)) = x; x_deriv(c::Fn2, (; x, t)) = c.f(t, x)
@testset "a throw in the pass, then the same model again" begin
    armed = Ref(true)
    f(t, x) = (armed[] && t isa ForwardDiff.Dual && ForwardDiff.value(t) > 0.3 && error("seeded"); -50x)
    struct_ = Fn2(f)
    s = Simulation(struct_; h_max = 1//10, algorithm = A); init!(s); step!(s; t_until = 0.2); cp = checkpoint(s)
    @test failure(() -> run!(s; t_end = 1.0)) isa StepError
    armed[] = false
    M_ = Model(struct_; h_max = 1//10, algorithm = A)
    init!(M_); while M_.executor.clock.t < 0.2; step!(M_); end; mcp = checkpoint(M_); armed[] = true; @test failure(() -> (for _ in 1:10; step!(M_); end)) isa StepError; armed[] = false
    restore!(M_, mcp); foreach(_ -> step!(M_), 1:8)
    r2 = Model(struct_; h_max = 1//10, algorithm = A); restore!(r2, mcp); foreach(_ -> step!(r2), 1:8); @test r2.executor.xbuf == M_.executor.xbuf
end
