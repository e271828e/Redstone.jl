using Redstone, ForwardDiff, StaticArrays, LinearAlgebra, Logging
import Redstone: AbstractComponent, Model, Group, Deployment, Simulation, Absolute, Rodas5P, BS3, DP5, init!, step!, run!, restore!, checkpoint, overlay!, replay!, trace,
    x_init, s_init, m_init, u_types, y_types, y_state, y_feedthrough, x_deriv, s_update, state_events, StateEvent, drop_partials, set, at, warnings, build,
    ServiceDual, _seconds, state, modes, latest, stage!, linearize, taps, get_state
import Redstone.Library: Source, Freeze, FirstOrderLag, Constant
global_logger(NullLogger())
head(s) = println("\n=== ", s)
short(e) = first(replace(sprint(showerror, e), '\n' => ' '), 500)
trythis(f) = try f() catch e; "THROWS " * string(nameof(typeof(e))) * ": " * short(e) end

head("Q1 a throw, then an interrupt, in the second pass of a Jacobian: the doors after it give the bits of a clean run")
const TRAP = Ref{Any}(nothing); const SEEN = Ref(0)
struct T1 <: AbstractComponent end
x_init(::T1) = SVector(ntuple(i -> 0.1i, 10)); m_init(::T1) = (g = 1.0, n = 0); u_types(::T1) = Float64; y_types(::T1) = Float64; y_state(::T1, (; x)) = x[1]
function x_deriv(::T1, (; x, m, u, t))
    if eltype(x) <: ForwardDiff.Dual && TRAP[] !== nothing && _seconds(t) > 0.42
        SEEN[] += 1; SEEN[] == 2 && (e = TRAP[]; TRAP[] = nothing; throw(e))
    end
    SVector(ntuple(i -> i == 1 ? -100m.g * (x[1] - u - sin(3t)) : x[i-1] - x[i] * (1 + x[i]^2), Val(10)))
end
state_events(::T1) = (up = StateEvent((_, (; x)) -> x[1] - 0.9, (_, (; m)) -> (m = (g = m.g * 1.5, n = m.n + 1),); localized = true),)
struct K1 <: AbstractComponent end
s_init(::K1) = 0; y_types(::K1) = Float64; y_state(::K1, (; s)) = 0.3 * isodd(s); s_update(::K1, (; s)) = s + 1
rig() = Group((; c = T1(), k = K1()); local_wires = ("k/y" => "c/u",))
newsim() = Simulation(rig(); h_max = 1//10, Δt_base = 1//10, algorithm = Rodas5P(1e-6, 1e-9))
clean = newsim(); init!(clean); step!(clean; t_until = 0.3); cp = checkpoint(clean); run!(clean; t_end = 1.0)
xc, mc = copy(clean.model.executor.xbuf), modes(clean, "c")
newmodel() = Model(rig(); h_max = 1//10, Δt_base = 1//10, algorithm = Rodas5P(1e-6, 1e-9))
to!(m, t) = while m.executor.clock.t < t; step!(m; land_at = t); end
cm = newmodel(); init!(cm); to!(cm, 0.3); mcp = checkpoint(cm); to!(cm, 1.0); xm, mm = copy(cm.executor.xbuf), modes(cm, "c")
for e in (ErrorException("trap"), InterruptException())
    m = newmodel()
    for (name, door) in ("restore!" => () -> restore!(m, mcp), "init!" => () -> init!(m))
        init!(m); to!(m, 0.3); SEEN[] = 0; TRAP[] = e
        r0 = trythis(() -> (to!(m, 1.0); "no throw")); TRAP[] = nothing
        println(first(r0, 90), " cursor ", (m.executor.cursor.phase, m.executor.cursor.index))
        println("  after ", name, ": same state, modes ", trythis(() -> (door(); to!(m, 1.0); (m.executor.xbuf == xm, modes(m, "c") == mm))), " events ", mm)
    end
end

head("Q2 a model with no continuous state, one of whose blocks cannot take a Dual")
struct NoDual <: AbstractComponent end
x_init(::NoDual) = nothing; y_types(::NoDual) = Float64; only64(t::Float64) = 2t; y_state(::NoDual, (; t)) = only64(t)
println("BS3:     ", trythis(() -> (Model(Group((; a = NoDual())); h_max = 1, algorithm = BS3()); "ok")))
println("Rodas5P: ", trythis(() -> (Model(Group((; a = NoDual())); h_max = 1, algorithm = Rodas5P()); "ok")))

head("Q3 discrete outputs and Freeze behind a Source: the warnings")
g = Group((; s = Source(sin), f = Freeze{Float64}(), l = FirstOrderLag(; τ = 1e-3), k = K1()); local_wires = ("s/y" => "f/u", "f/y" => "l/u"))
d = Deployment(g; h_max = 1, Δt_base = 1//10, algorithm = Rodas5P()); foreach(w -> println(Redstone.message(w)), warnings(d))

head("Q4 a branch on `x == 0`, `iszero`, at the Dual pass")
struct Guarded{F} <: AbstractComponent; f::F; end
x_init(::Guarded) = 0.0; y_types(::Guarded) = Float64; y_state(::Guarded, (; x)) = x; x_deriv(c::Guarded, (; x)) = c.f(x)
for (n, f) in ("x == 0" => x -> 1 - (x == 0 ? zero(x) : sqrt(x)), "x <= 0" => x -> 1 - (x <= 0 ? zero(x) : sqrt(x)))
    sim = Simulation(Group((; c = Guarded(f))); h_max = 1//10, algorithm = Rodas5P()); init!(sim); step!(sim)
    println(n, ": warned ", only(w for w in latest(sim).status.writers if w.who == "loop").totals.nonfinite_partial)
end

head("Q5 a pinned output that follows the time, as the docstring says, without a warning")
struct PT <: AbstractComponent end
x_init(::PT) = nothing; y_types(::PT) = Redstone.Pinned{Float64}; y_state(::PT, (; t)) = sin(drop_partials(t))
for (n, s) in ("Source" => Source(sin), "pinned" => PT())
    d = Deployment(Group((; s, l = FirstOrderLag(; τ = 1e-4)); local_wires = ("s/y" => "l/u",)); h_max = 1, algorithm = Rodas5P(1e-5, 1e-8))
    sim = Simulation(d); init!(sim); run!(sim; t_end = 1.0); println(n, ": steps ", latest(sim).boundary, " warnings ", length(warnings(d)))
end

head("Q6 a Unix clock and an h_min, first pass count at n = 8 states")
println("done")
