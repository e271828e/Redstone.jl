# Runs on either branch: julia --startup-file=no --project=<tree>/test leads.jl
# Rules, written before the numbers:
#  A. time hidden by `Source`: a defect if it costs over 1.5 times the attempts of the same forcing read from `t` inside.
#  B. a model at a `Dual` with `Freeze` or `Source`: a defect if it cannot be built or stepped where DP5 can.
#     Partials: compared with a central difference of two runs at 1e-11, in units of reltol*|partial|.
#  C. the retry after a tick: a defect if a `StepFloor` is reported under the default budget and h_min where the other branch has none.
using Redstone, ForwardDiff, StaticArrays, Logging
import Redstone: Model, Simulation, Group, Absolute, init!, step!, run!, set, state, Rodas5P, DP5, BS3, AbstractComponent,
    x_init, u_types, x_deriv, y_state, y_types, latest, Library, ServiceDual, Pinned, checkpoint, s_init, s_update
global_logger(ConsoleLogger(stderr, Logging.Error))
writer_status(snap, who) = only(w for w in snap.status.writers if w.who == who)
const PART = ARGS[1]
const NF = Ref(0); const ND = Ref(0)
cnt(::Float64) = (NF[] += 1); cnt(::Any) = (ND[] += 1)
struct Lag{K} <: AbstractComponent; λ::Float64; end          # K: forcing from :u or :t
Redstone.x_init(::Lag) = (x = 1.0, z = 0.5)
Redstone.u_types(::Lag) = (r = Float64,)
Redstone.y_types(::Lag) = (y = Float64,)
Redstone.y_state(::Lag, (; x)) = (y = x.x,)
Redstone.x_deriv(c::Lag{:u}, (; x, u, t)) = (cnt(x.x); (x = -c.λ * (x.x - u.r), z = x.x - x.z * abs(x.z)))
Redstone.x_deriv(c::Lag{:t}, (; x, u, t)) = (cnt(x.x); (x = -c.λ * (x.x - cos(3t)) + 0 * u.r, z = x.x - x.z * abs(x.z)))
driven(K, λ) = Group((s = Library.Source(t -> cos(3t)), p = Lag{K}(λ)); local_wires = ("s/y" => "p/r",))
if PART == "A"
println("A. forcing by Source or in the component: boundaries, evaluations Float64/Dual, floor reports, error of x and z")
for λ in (1e2, 1e4, 1e6), tol in (1e-3, 1e-6, 1e-9)
    out = String[]
    ref = (s = Simulation(driven(:t, λ); h_max = 1, algorithm = Rodas5P(1e-11, 1e-13)); init!(s); run!(s; t_end = 10.0); state(s, "p"))
    for K in (:t, :u), A in (Rodas5P, DP5)
        A === DP5 && λ > 1e4 && continue
        s = Simulation(driven(K, λ); h_max = 1, algorithm = A(reltol = tol, abstol = tol * 1e-3)); init!(s); NF[] = ND[] = 0
        run!(s; t_end = 10.0); x = state(s, "p")
        push!(out, "$K $A $(latest(s).boundary) ($(NF[])/$(ND[])) fl $(writer_status(latest(s), "loop").totals.step_floor) err $(round(maximum(abs, (x.x - ref.x, x.z - ref.z)); sigdigits = 2))")
    end
    println("  λ $λ tol $tol | ", join(out, " | "))
end
end
struct Cubic <: AbstractComponent; λ::Float64; end
Redstone.x_init(::Cubic) = (v = 1.0, f = 0.3)
Redstone.u_types(::Cubic) = (r = Float64,)
Redstone.y_types(::Cubic) = (y = Float64,)
Redstone.y_state(::Cubic, (; x)) = (y = x.f,)
Redstone.x_deriv(c::Cubic, (; x, u, t)) = (v = -x.v^3 * abs(x.v) + x.f + u.r, f = -c.λ * (x.f - sin(t) * x.v))
struct Toggle <: AbstractComponent; a::Float64; end
Redstone.s_init(::Toggle) = (k = 0,)
Redstone.y_types(::Toggle) = (y = Float64,)
Redstone.y_state(c::Toggle, (; s)) = (y = isodd(s.k) ? c.a : -c.a,)
Redstone.s_update(::Toggle, (; s)) = (k = s.k + 1,)
struct Act <: AbstractComponent; λ::Float64; end
Redstone.x_init(::Act) = (a = 0.0, v = 0.0, q = 0.1)
Redstone.u_types(::Act) = (r = Float64,)
Redstone.y_types(::Act) = (y = Float64,)
Redstone.y_state(::Act, (; x)) = (y = x.a,)
Redstone.x_deriv(c::Act, (; x, u)) = (cnt(x.a); (a = -c.λ * (x.a - u.r + 0.1x.q), v = x.a - 0.3x.v * abs(x.v), q = 50.0 * (x.v - x.q)))
struct Half <: AbstractComponent end
Redstone.x_init(::Half) = nothing
Redstone.u_types(::Half) = (u = Float64,)
Redstone.y_types(::Half) = (y = Float64,)
Redstone.y_feedthrough(::Half, (; u)) = (y = 0.5u.u,)
if PART == "B"
println("B. a model at a `Dual`")
models = ("plain" => () -> Group((d = Toggle(1.0), p = Cubic(1e3), g = Half()); local_wires = ("p/y" => "g/u", "g/y" => "p/r"), sample_times = (d = Absolute(1//2),)),
          "Source" => () -> Group((d = Toggle(1.0), s = Library.Source(cos), p = Cubic(1e3)); local_wires = ("s/y" => "p/r",), sample_times = (d = Absolute(1//2),)),
          "Freeze" => () -> Group((d = Toggle(1.0), p = Cubic(1e3), g = Library.Freeze{Float64}()); local_wires = ("p/y" => "g/u", "g/y" => "p/r"), sample_times = (d = Absolute(1//2),)))
function endstate(root, alg, dv)
    m = Model(root(); h_max = 1//2, algorithm = alg); init!(m); m.executor.xbuf .+= dv; m.fresh = false
    m.stepper === nothing; Redstone.discontinuity!(m.stepper)
    while m.executor.clock.t < 1.9999; step!(m); end; @assert m.executor.clock.t == 2.0; copy(m.executor.xbuf), m.executor.clock.t
end
for (name, root) in models, alg in (Rodas5P(1e-3, 1e-6), Rodas5P(1e-6, 1e-9), DP5(1e-6, 1e-9))
    r = try
        m = Model(root(), ServiceDual; h_max = 1//2, algorithm = alg); init!(m)
        x = m.executor.xbuf; for i in 1:2; x[i] = ServiceDual(ForwardDiff.value(x[i]), ForwardDiff.Partials(ntuple(j -> j == i ? 1.0 : 0.0, 8))); end
        m.fresh = false; Redstone.discontinuity!(m.stepper)
        while ForwardDiff.value(m.executor.clock.t) < 1.9999; step!(m); end
        P = [ForwardDiff.partials(m.executor.xbuf[i], j) for i in 1:2, j in 1:2]
        δ = 1e-4; fine = DP5(1e-12, 1e-14)
        F = hcat((( first(endstate(root, fine, δ .* (1:2 .== j))) .- first(endstate(root, fine, -δ .* (1:2 .== j))) ) ./ 2δ for j in 1:2)...)
        off = maximum(abs.(P .- F)) / maximum(abs, F)
        "P $(round.(P; sigdigits = 4)) differences $(round.(F; sigdigits = 4)), off by $(round(off; sigdigits = 2)) of the largest, $(round(off / alg.reltol; sigdigits = 3)) reltol"
    catch e
        "FAILS: " * first(replace(sprint(showerror, e), "\n" => " "), 330)
    end
    println("  ", rpad(name, 8), alg, "  ", r)
end
end
if PART == "C"
println("C. a kick at every tick: boundaries per tick, evaluations, floor reports")
for λ in (1e2, 1e3, 1e4, 1e5), kick in (0.1, 100.0), tol in (1e-3, 1e-6)
    s = Simulation(Group((d = Toggle(kick), p = Act(λ)); local_wires = ("d/y" => "p/r",), sample_times = (d = Absolute(1//10),));
                   h_max = 1//10, algorithm = Rodas5P(tol, tol * 1e-3)); init!(s); NF[] = ND[] = 0; run!(s; t_end = 5.0)
    println("  λ $λ kick $kick tol $tol: $(latest(s).boundary / 50) per tick, evals $(NF[])/$(ND[]), floor $(writer_status(latest(s), "loop").totals.step_floor)")
end
end
