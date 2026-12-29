# Conference probe 1, run alike against both branches:
#   julia --startup-file=no --project=<worktree> probe1.jl
# A: a stiff lag forced through `Source`, and the same forcing read from `t` in the flow.
# B: a model at a `Dual` with a `Source` or a `Freeze`, under Rodas5P.
# C: ticked stiff plants, the attempts a tick and the steps that spend the attempt budget.
# Counts alone, no timing.
using Redstone, ForwardDiff, Printf, Logging
const R = Redstone
import Redstone: AbstractAlgorithm, AbstractStepper, AbstractComponent, Model, BS3, Rodas5P, ServiceDual,
    bind_stepper, propose, proposes, attempt!, start!, start_point, end_point, checkpoint_stepper,
    restore_stepper!, reset_stepper!, discontinuity!, dense!, x_init, s_init, u_types, y_types, y_state,
    x_deriv, s_update, Group, init!, step!, build, Deployment, Executor
import Redstone.Library: Freeze, Source, Fn

quiet(f) = with_logger(f, NullLogger())

struct Counted{A} <: AbstractAlgorithm; inner::A; end
mutable struct Wrapped{S} <: AbstractStepper
    const inner::S
    attempts::Int; t::Float64; streak::Int; worst::Int; spent::Int; budget::Int
end
bind_stepper(a::Counted, d::Deployment, e::Executor) = Wrapped(bind_stepper(a.inner, d, e), 0, NaN, 0, 0, 0, d.attempt_budget)
proposes(a::Counted) = proposes(a.inner)
propose(s::Wrapped) = propose(s.inner)
for f in (:checkpoint_stepper, :reset_stepper!, :discontinuity!, :start_point, :end_point)
    @eval $f(s::Wrapped) = $f(s.inner)
end
start!(s::Wrapped, m, r, h) = start!(s.inner, m, r, h)
restore_stepper!(s::Wrapped, c) = restore_stepper!(s.inner, c)
dense!(s::Wrapped, x̂, ẋ₁, θ::Float64, h′) = dense!(s.inner, x̂, ẋ₁, θ, h′)
function close_streak!(s::Wrapped)
    s.worst = max(s.worst, s.streak)
    s.streak >= s.budget && (s.spent += 1)
    s.streak = 0
end
function attempt!(s::Wrapped, m::Model, h)
    t = R._seconds(m.executor.clock.t)
    t == s.t || (close_streak!(s); s.t = t)
    s.attempts += 1
    ok = attempt!(s.inner, m, h)
    ok || (s.streak += 1)
    ok
end
fly!(m, t_end) = (while R._seconds(m.executor.clock.t) < t_end - 1e-9; step!(m; land_at = t_end); end; m)
value(x) = R._seconds(x)

# --- A -----------------------------------------------------------------------------------
struct Follow <: AbstractComponent; λ::Float64; end
x_init(::Follow) = 1.0; u_types(::Follow) = Float64; y_types(::Follow) = Float64; y_state(::Follow, (; x)) = x
x_deriv(c::Follow, (; x, u)) = -c.λ * (x - u)
struct FollowTime <: AbstractComponent; λ::Float64; end
x_init(::FollowTime) = 1.0; y_types(::FollowTime) = Float64; y_state(::FollowTime, (; x)) = x
x_deriv(c::FollowTime, (; x, t)) = -c.λ * (x - cos(t))
wire(s, p) = Group((; s, p); local_wires = ("s/y" => "p/u",))
exact(λ, t) = (λ^2 * cos(t) + λ * sin(t)) / (λ^2 + 1) + (1 - λ^2 / (λ^2 + 1)) * exp(-λ * t)

println("A. x' = -λ(x - cos t) over 2 s, one tick a second: attempts, and the end error in tolerances")
for λ in (1e3, 1e5), tol in (1e-3, 1e-6), (name, g) in (("through Source", wire(Source(cos), Follow(λ))), ("t in the flow", FollowTime(λ))),
    (an, A) in (("Rodas5P", Rodas5P), ("BS3", BS3))
    an == "BS3" && (name != "through Source" || λ > 1e3) && continue
    try
        m = quiet(() -> Model(g; Δt_base = 1//1, h_max = 1//1, h_min = 1//10^12, algorithm = Counted(A(; reltol = tol, abstol = 1e-3tol))))
        quiet(() -> (init!(m); fly!(m, 2.0)))
        x = value(m.executor.xbuf[1]); ref = exact(λ, 2.0)
        @printf("  λ=%.0e tol=%.0e %-15s %-8s attempts %6d  error %9.3g\n", λ, tol, name, an, m.stepper.attempts,
                abs(x - ref) / (1e-3tol + tol * abs(ref)))
    catch err
        @printf("  λ=%.0e tol=%.0e %-15s %-8s throws %s\n", λ, tol, name, an, first(sprint(showerror, err), 200))
    end
end

# --- B -----------------------------------------------------------------------------------
struct Flow2 <: AbstractComponent; k::Float64; end
x_init(::Flow2) = 1.0; u_types(::Flow2) = (u = Float64,); y_types(::Flow2) = (y = Float64,); y_state(::Flow2, (; x)) = (y = x,)
x_deriv(c::Flow2, (; u)) = -c.k * (u.u - 0.5)
around(k, f) = Group((; p = Flow2(k), f); local_wires = ("p/y" => "f/u", "f/y" => "p/u"))
println("B. a model at ServiceDual under Rodas5P, built, initialized and run for 1 s")
for (name, g) in (("Source(cos) into a lag", wire(Source(cos), Follow(10.0))), ("a loop through Freeze", around(1.0, Freeze{Float64}())),
                  ("a loop through a plain Fn", around(1.0, Fn{Float64}(identity))), ("t in the flow", FollowTime(10.0)))
    for (an, a) in (("Rodas5P", Rodas5P()), ("BS3", BS3()))
        result = try
            m = quiet(() -> Model(g, ServiceDual; Δt_base = 1//1, h_max = 1//1, algorithm = a))
            quiet(() -> (init!(m); fly!(m, 1.0)))
            "runs, x = $(round(value(m.executor.xbuf[1]); sigdigits = 6))"
        catch err
            "refused or throws: " * replace(first(sprint(showerror, err), 260), '\n' => ' ')
        end
        println("  ", rpad(name, 27), rpad(an, 8), result)
    end
end

# --- C -----------------------------------------------------------------------------------
struct Act <: AbstractComponent; λ::Float64; end
x_init(::Act) = 0.0; u_types(::Act) = Float64; y_types(::Act) = Float64; y_state(::Act, (; x)) = x
x_deriv(c::Act, (; x, u)) = c.λ * (u - x)
struct Lag <: AbstractComponent; a::Float64; end
x_init(::Lag) = 0.0; u_types(::Lag) = Float64; y_types(::Lag) = Float64; y_state(::Lag, (; x)) = x
x_deriv(c::Lag, (; x, u)) = c.a * (u - x - 0.1x^3)
struct PI <: AbstractComponent; T::Float64; end
s_init(::PI) = (i = 0.0,); u_types(::PI) = (v = Float64,); y_types(::PI) = Float64
y_state(::PI, (; s)) = s.i; s_update(c::PI, (; s, u)) = (i = s.i + 2c.T * (1.0 - u.v),)
# a bang-bang law: the command jumps by 2 whenever the plant's output crosses the set point's side
struct Bang <: AbstractComponent end
s_init(::Bang) = (c = 1.0,); u_types(::Bang) = (v = Float64,); y_types(::Bang) = Float64
y_state(::Bang, (; s)) = s.c; s_update(::Bang, (; s, u)) = (c = u.v > 0.02 ? -1.0 : (u.v < -0.02 ? 1.0 : s.c),)
function plant(n, λ, T, ctl)
    ks = (:act, ntuple(i -> Symbol(:l, i), n - 1)...)
    cs = (Act(λ), ntuple(i -> Lag(1.0 + i / n), n - 1)...)
    Group((; NamedTuple{ks}(cs)..., ctl); sample_times = (; ctl = R.Absolute(T)),
          local_wires = ("ctl/y" => "act/u", "act/y" => "l1/u", "l1/y" => "ctl/v", ntuple(i -> "l$i/y" => "l$(i + 1)/u", n - 2)...))
end
println("C. ticked plants of 4 states, 10 ms ticks, 2 s: attempts a tick, the longest run of rejections in a step,")
println("   and the steps that spent the attempt budget, at the default floor and at h_min = 1e-10")
for (cn, ctl) in (("PI", PI(0.01)), ("bang-bang", Bang())), tol in (1e-3, 1e-6), λT in (10, 100, 1000, 10_000), floor in (:default, :low)
    T = 1//100; λ = 100.0λT
    try
        kw = floor === :low ? (; h_min = 1//10^10) : (;)
        m = quiet(() -> Model(plant(4, λ, T, ctl); Δt_base = T, h_max = T, algorithm = Counted(Rodas5P(; reltol = tol, abstol = 1e-3tol)), kw...))
        quiet(() -> (init!(m); fly!(m, 2.0)))
        s = m.stepper; close_streak!(s)
        @printf("  %-9s tol=%.0e λT=%5d floor %-7s attempts a tick %6.2f  longest rejections %2d  budget spent %3d (budget %d)\n",
                cn, tol, λT, floor, s.attempts / 200, s.worst, s.spent, s.budget)
    catch err
        @printf("  %-9s tol=%.0e λT=%5d floor %-7s throws %s\n", cn, tol, λT, floor, replace(first(sprint(showerror, err), 200), '\n' => ' '))
    end
end
