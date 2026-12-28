# Variants of the controller's rule on an accepted attempt whose length the Model changed.
# From the repo's root: julia --project=test <this file>
using Redstone, Printf
import Redstone: AbstractComponent, StepHooks, step_start!, settled!, step!, Model, BS3, DP5, Absolute, Group,
    StateEvent, x_init, m_init, s_init, y_types, u_types, y_state, x_deriv, s_update, state_events, state,
    RKStepper, _control_constants, STEP_SAFETY, STEP_GROWTH, STEP_SHRINK, STEP_STRONGEST,
    STEP_MEMORY_FLOOR

const VARIANT = Ref(:today)
const H_MAX = Ref(1.0)
const H_MIN = Ref(1e-6)
const COUNT = zeros(Int, 4)        # attempts, rejected, changed-length accepted, phantom rejections
const NOISE_RATIO = Ref(0.0)       # :asif_guard extrapolates only from h ≥ ratio·reference

@eval Redstone _decide!(stepper::RKStepper{A}, h::Float64, scaled_error::Float64) where {A} =
    Main.decide(stepper, A, h, scaled_error)

function decide(stepper, ::Type{A}, h::Float64, err::Float64) where {A}
    control = stepper.control
    (; order, pi_error, pi_memory) = _control_constants(A)
    starting = control.proposal == Inf
    COUNT[1] += 1
    if !isfinite(err) || err > 1
        COUNT[2] += 1
        shrink = isfinite(err) ? max(STEP_STRONGEST, STEP_SAFETY * err^(-1 / order)) : STEP_STRONGEST
        control.proposal = h * shrink
        return true & false
    end
    v = VARIANT[]
    p = control.proposal
    clamped = clamp(p, H_MIN[], H_MAX[])
    if v === :peerfix && p > STEP_GROWTH * h && STEP_SAFETY * err^(-1 / order) ≥ STEP_GROWTH
        COUNT[3] += 1
        return true
    end
    if v === :sliver && !starting && p > STEP_GROWTH * h
        COUNT[3] += 1
        return true
    end
    if v in (:raw_reach10, :raw_reach100, :raw_reach2, :clamped_reach10, :peer)
        q = v === :clamped_reach10 ? clamped : p
        reach = v === :raw_reach100 ? 100.0 : v === :raw_reach2 ? 2.0 : 10.0
        L, E = h, err
        if !starting && q > h                # a lengthened attempt is read at its own length
            COUNT[3] += 1
            if v === :peer
                L = min(q, 10h); E = err * (L / h)^order
                if E > 1
                    COUNT[4] += 1
                    control.proposal = STEP_SAFETY * L * E^(-1 / order)
                    return true
                elseif q > 10h
                    return true
                end
            else
                q > reach * h && return true  # past the attempt's reach: nothing learned
                L = q; E = err * (L / h)^order
                if E > 1
                    COUNT[4] += 1
                    control.proposal = L * max(STEP_STRONGEST, STEP_SAFETY * E^(-1 / order))
                    return true
                end
            end
        end
        factor = control.memory == 0.0 ? STEP_SAFETY * E^(-1 / order) :
                 STEP_SAFETY * E^-pi_error * control.memory^pi_memory
        control.proposal = L * clamp(factor, STEP_SHRINK, STEP_GROWTH)
        control.memory = max(E, STEP_MEMORY_FLOOR)
        return true
    end
    reference = (starting || v === :today || v === :icontrol || v === :sliver || v === :peerfix) ? h : v === :asif_raw ? p : clamped
    v === :asif_short && (reference = max(reference, h))
    changed = reference != h
    changed && (COUNT[3] += 1)
    if v === :icontrol
        control.proposal = h * clamp(STEP_SAFETY * err^(-1 / order), STEP_SHRINK, STEP_GROWTH)
        control.memory = 0.0
        return true
    end
    if changed && v === :elementary
        # the integral gain alone, bounded about the reference, and the history dropped
        control.proposal = clamp(STEP_SAFETY * h * err^(-1 / order), STEP_SHRINK * reference, STEP_GROWTH * reference)
        control.memory = 0.0
        return true
    end
    if changed && v === :elementary_keep
        # the integral gain alone, and the scaled error kept as the history
        scaled = err * (reference / h)^order
        control.proposal = clamp(STEP_SAFETY * h * err^(-1 / order), STEP_SHRINK * reference, STEP_GROWTH * reference)
        scaled ≤ 1 && (control.memory = max(scaled, STEP_MEMORY_FLOOR))
        return true
    end
    if changed && v === :frozen
        scaled = err * (reference / h)^order
        if scaled > 1
            COUNT[4] += 1
            control.proposal = reference * max(STEP_STRONGEST, STEP_SAFETY * scaled^(-1 / order))
        end
        return true
    end
    if changed && v === :asif_guard && h < NOISE_RATIO[] * reference
        return true                 # too short to extrapolate from: the controller learns nothing
    end
    # :today, and the "as if" variants, which take the reference as the attempt
    scaled = err * (reference / h)^order
    if scaled > 1
        COUNT[4] += 1
        if v === :asif_today        # past 1 the attempt is read as today, at its own length
            reference, scaled = h, err
        elseif v !== :asif_pi       # :asif_pi runs the same rule past 1
            control.proposal = reference * max(STEP_STRONGEST, STEP_SAFETY * scaled^(-1 / order))
            return true
        end
    end
    factor = control.memory == 0.0 ? STEP_SAFETY * scaled^(-1 / order) :
             STEP_SAFETY * scaled^-pi_error * control.memory^pi_memory
    control.proposal = reference * clamp(factor, STEP_SHRINK, STEP_GROWTH)
    v === :asif_raw && (control.proposal = min(control.proposal, STEP_GROWTH * h))
    control.memory = max(scaled, STEP_MEMORY_FLOOR)
    true
end

# --- models -----------------------------------------------------------------------------------
struct VdP <: AbstractComponent; events::Bool; end
x_init(::VdP) = (p = 1.0, v = 0.0)
m_init(::VdP) = (count = 0,)
u_types(::VdP) = (f = Float64,)
y_types(::VdP) = (p = Float64,)
y_state(::VdP, (; x)) = (p = x.p,)
x_deriv(::VdP, (; x, u)) = (p = x.v, v = 2 * (1 - x.p^2) * x.v - x.p + u.f)
vg(c::VdP, (; x)) = c.events ? x.p - 0.5 : -one(x.p)
vh(::VdP, (; m)) = (m = (count = m.count + 1,),)
state_events(::VdP) = (up = StateEvent(vg, vh; localized = true),)

struct Ctl <: AbstractComponent end
s_init(::Ctl) = 0.0
u_types(::Ctl) = (p = Float64,)
y_types(::Ctl) = (f = Float64,)
y_state(::Ctl, (; s)) = (f = s,)
s_update(::Ctl, (; u)) = -0.3 * u.p

struct Kepler <: AbstractComponent; e::Float64; end
x_init(c::Kepler) = (rx = 1 - c.e, ry = 0.0, vx = 0.0, vy = sqrt((1 + c.e) / (1 - c.e)))
y_types(::Kepler) = (p = Float64,)
y_state(::Kepler, (; x)) = (p = x.rx,)
function x_deriv(::Kepler, (; x))
    r3 = sqrt(x.rx^2 + x.ry^2)^3
    (rx = x.vx, ry = x.vy, vx = -x.rx / r3, vy = -x.ry / r3)
end

# at rest: no error at any length
struct Rest <: AbstractComponent end
x_init(::Rest) = (a = 1.0,)
y_types(::Rest) = (p = Float64,)
y_state(::Rest, (; x)) = (p = x.a,)
x_deriv(::Rest, (; x)) = (a = 0.0,)

# a damped oscillator at rest but for a narrow pulse of force every 20 s
struct Burst <: AbstractComponent end
x_init(::Burst) = (p = 0.0, v = 0.0)
y_types(::Burst) = (p = Float64,)
y_state(::Burst, (; x)) = (p = x.p,)
pulse(t) = 400 * exp(-((mod(t, 20.0) - 10.0) / 0.05)^2)
x_deriv(::Burst, (; x, t)) = (p = x.v, v = -x.p - 0.5 * x.v + pulse(t))

# a fast mode that follows a slow one: stability bounds BS3's step near 2.5 / rate
struct Stiff <: AbstractComponent; rate::Float64; end
x_init(::Stiff) = (a = 1.0, b = 0.0, f = 1.0)
y_types(::Stiff) = (p = Float64,)
y_state(::Stiff, (; x)) = (p = x.f,)
x_deriv(c::Stiff, (; x)) = (a = x.b, b = -x.a, f = -c.rate * (x.f - x.a))

struct Tick <: AbstractComponent end
s_init(::Tick) = 0.0
y_types(::Tick) = (n = Float64,)
y_state(::Tick, (; s)) = (n = s,)
s_update(::Tick, (; s)) = s + 1.0

vdp_loop(dt; events = true) = () -> Group((; c = VdP(events), k = Ctl());
    local_wires = ("c/p" => "k/p", "k/f" => "c/f"), sample_times = (; k = Absolute(dt)))
vdp_two(dt1, dt2) = () -> Group((; c = VdP(false), k = Ctl(), a = Tick());
    local_wires = ("c/p" => "k/p", "k/f" => "c/f"), sample_times = (; k = Absolute(dt1), a = Absolute(dt2)))
vdp_free() = Group((; c = VdP(false), k = Redstone.Library.Constant(0.0)); local_wires = ("k/y" => "c/f",))
kepler_ticked(e, dt) = () -> Group((; c = Kepler(e), a = Tick()); sample_times = (; a = Absolute(dt)))
kepler_free(e) = () -> Group((; c = Kepler(e),))
ticked(c, dt) = () -> Group((; c, a = Tick()); sample_times = (; a = Absolute(dt)))
free(c) = () -> Group((; c,))

# --- the run ----------------------------------------------------------------------------------
mutable struct Rec{M} <: StepHooks
    model::M; ts::Vector{Float64}; xs::Vector{Vector{Float64}}
end
step_start!(::Rec) = false
function settled!(h::Rec)
    push!(h.ts, h.model.exec.clock.t)
    push!(h.xs, collect(Float64, values(state(h.model, "c"))))
    false
end

function fly(make, stop; land_at = Float64[], kw...)
    model = Model(make(); kw...)
    hooks = Rec(model, Float64[], Vector{Float64}[])
    Redstone.init!(model; hooks)
    fill!(COUNT, 0)
    stops = sort!([Float64.(land_at); stop])
    i = 1
    while model.exec.clock.t < stop
        while stops[i] ≤ model.exec.clock.t + 4 * eps(model.exec.clock.t); i += 1; end
        step!(model, hooks; land_at = stops[i])
    end
    (ts = hooks.ts, xs = hooks.xs, count = copy(COUNT), control = model.stepper.control)
end

# the largest error over the instants in `at` that both runs hold
function worst(run, reference, at)
    index = Dict(t => i for (i, t) in enumerate(reference.ts))
    e = 0.0
    for (t, x) in zip(run.ts, run.xs)
        (t in at && haskey(index, t)) || continue
        e = max(e, maximum(abs, x .- reference.xs[index[t]]))
    end
    e
end

const VARIANTS = (:today, :asif_clamped, :asif_raw, :asif_guard, :asif_today, :asif_pi, :elementary, :icontrol)

BS3_TOLS = (1e-3, 1e-4, 1e-5, 1e-6, 1e-7)
DP5_TOLS = (1e-4, 1e-6, 1e-8, 1e-10)

# today's attempts at the error `e`, by log-log interpolation of its curve
function at_equal_error(curve, e)
    pts = sort([(log(err), log(n)) for (n, err) in curve])
    length(pts) == 1 && return exp(pts[1][2])
    i = clamp(searchsortedlast(first.(pts), log(e)), 1, length(pts) - 1)
    (x0, y0), (x1, y1) = pts[i], pts[i + 1]
    exp(y0 + (y1 - y0) * (log(e) - x0) / (x1 - x0))
end

function compare(name, make, stop, at; land_at = Float64[], h_max = 1, h_min = 1 // 10^7, variants = VARIANTS,
                 methods = ((BS3, BS3_TOLS), (DP5, DP5_TOLS)))
    H_MAX[], H_MIN[] = Float64(h_max), Float64(h_min)
    VARIANT[] = :today
    reference = fly(make, stop; land_at, algorithm = DP5(reltol = 1e-13, abstol = 1e-13), h_max = 1 // 50, h_min = 1 // 10^9,
                    localization_budget = 10^6, localization_abstol = 1e-12)
    grid = Set(Float64.(at))
    println("\n== ", name, "  (h_max = ", h_max, ")")
    for (method, tols) in methods
        println("  ", method, " at reltol = ", tols, ", abstol = reltol / 1000: attempts/rejected, worst error on the grid")
        today = Tuple{Int,Float64}[]
        for v in variants
            VARIANT[] = v
            cells, ratios = String[], Float64[]
            for tol in tols
                run = fly(make, stop; land_at, algorithm = method(reltol = tol, abstol = tol / 1000), h_max, h_min,
                          localization_budget = 10^6, localization_abstol = 1e-10)
                e = worst(run, reference, grid)
                v === :today && push!(today, (run.count[1], e))
                push!(cells, @sprintf("%6d/%-4d %.1e", run.count[1], run.count[2], e))
                push!(ratios, run.count[1])
            end
            raw = [100 * ratios[i] / today[i][1] for i in eachindex(tols)]
            println("    ", rpad(v, 13), join(cells, " | "))
            v === :today || println("    ", " "^13, "raw %:        ", join((@sprintf("%5.1f", r) for r in raw), "  "))
            if v !== :today
                # the variant's own points against today's curve
                VARIANT[] = v
                eq = Float64[]
                for (i, tol) in enumerate(tols)
                    m = match(r"/\d+\s+(\S+)$", cells[i])
                    e = parse(Float64, m.captures[1])
                    push!(eq, 100 * ratios[i] / at_equal_error(today, e))
                end
                println("    ", " "^13, "equal-error %: ", join((@sprintf("%5.1f", r) for r in eq), "  "))
            end
        end
    end
end

NOISE_RATIO[] = 0.01
scenario = isempty(ARGS) ? "all" : ARGS[1]

if scenario in ("all", "vdp")
    compare("VdP loop, tick every 0.1 s, localized event", vdp_loop(1 // 10), 60.0, (1:600) ./ 10)
    compare("VdP loop, tick every 0.1 s, no event", vdp_loop(1 // 10; events = false), 60.0, (1:600) ./ 10)
    compare("VdP loop, tick every 0.5 s, no event", vdp_loop(1 // 2; events = false), 60.0, (1:120) ./ 2)
    compare("VdP loop, tick every 0.02 s, no event", vdp_loop(1 // 50; events = false), 60.0, (1:60) ./ 1)
end
if scenario in ("all", "multi")
    compare("VdP loop, ticks every 1/10 s and 1/7 s", vdp_two(1 // 10, 1 // 7), 60.0, (1:600) ./ 10)
    compare("VdP loop, ticks every 1/10 s and 100/999 s", vdp_two(1 // 10, 100 // 999), 60.0, (1:600) ./ 10)
end
if scenario in ("all", "kepler")
    compare("Kepler e = 0.8, tick every 0.1 s", kepler_ticked(0.8, 1 // 10), 30.0, (1:300) ./ 10)
    compare("Kepler e = 0.8, tick every 1 s", kepler_ticked(0.8, 1), 30.0, 1:30; h_max = 2)
end
if scenario in ("all", "cuts")
    compare("Kepler e = 0.8, no tick, land_at every 0.1 s", kepler_free(0.8), 30.0, (1:300) ./ 10; land_at = (1:300) ./ 10)
    compare("Kepler e = 0.8, no tick, land_at every 1 s", kepler_free(0.8), 30.0, 1:30; land_at = 1:30, h_max = 2)
    compare("VdP free, land_at every 0.1 s", vdp_free, 60.0, (1:600) ./ 10; land_at = (1:600) ./ 10)
    compare("Kepler e = 0.8, no tick, no land_at, h_max = 1/4 binds", kepler_free(0.8), 30.0, [30.0]; h_max = 1 // 4)
    compare("Kepler e = 0.8, no tick, no land_at", kepler_free(0.8), 30.0, [30.0]; h_max = 5)
end
if scenario in ("all", "slivers")
    compare("VdP loop, tick every 0.1 s, land_at 1e-7 s before each", vdp_loop(1 // 10; events = false), 60.0, (1:600) ./ 10;
            land_at = (1:600) ./ 10 .- 1e-7, h_min = 1 // 10^9)
    compare("Kepler, no tick, land_at pairs 1e-9 s apart every 1 s", kepler_free(0.8), 30.0, 1:30;
            land_at = sort!([1.0:30.0; (1.0:30.0) .+ 1e-9]), h_max = 2, h_min = 1 // 10^10)
end

REACH = (:today, :asif_clamped, :clamped_reach10, :raw_reach2, :raw_reach10, :raw_reach100, :peer)
if scenario == "reach"
    compare("VdP loop, tick every 0.1 s, localized event", vdp_loop(1 // 10), 60.0, (1:600) ./ 10; variants = REACH)
    compare("VdP loop, tick every 0.02 s, no event", vdp_loop(1 // 50; events = false), 60.0, (1:60) ./ 1; variants = REACH)
    compare("VdP loop, ticks every 1/10 s and 100/999 s", vdp_two(1 // 10, 100 // 999), 60.0, (1:600) ./ 10; variants = REACH)
    compare("Kepler e = 0.8, tick every 0.1 s", kepler_ticked(0.8, 1 // 10), 30.0, (1:300) ./ 10; variants = REACH)
    compare("Kepler e = 0.8, no tick, land_at every 0.1 s", kepler_free(0.8), 30.0, (1:300) ./ 10; land_at = (1:300) ./ 10, variants = REACH)
    compare("Kepler e = 0.8, no tick, no land_at, h_max = 1/4 binds", kepler_free(0.8), 30.0, [30.0]; h_max = 1 // 4, variants = REACH)
    compare("VdP loop, tick every 0.1 s, land_at 1e-7 s before each", vdp_loop(1 // 10; events = false), 60.0, (1:600) ./ 10;
            land_at = (1:600) ./ 10 .- 1e-7, h_min = 1 // 10^9, variants = REACH)
    compare("Kepler, no tick, land_at pairs 1e-9 s apart every 1 s", kepler_free(0.8), 30.0, 1:30;
            land_at = sort!([1.0:30.0; (1.0:30.0) .+ 1e-9]), h_max = 2, h_min = 1 // 10^10, variants = REACH)
end
if scenario == "stress"
    compare("Burst, tick every 0.02 s", ticked(Burst(), 1 // 50), 60.0, (1:60) ./ 1; variants = REACH)
    compare("Burst, tick every 0.5 s", ticked(Burst(), 1 // 2), 60.0, (1:120) ./ 2; variants = REACH)
    compare("Burst, no tick, land_at every 0.1 s", free(Burst()), 60.0, (1:600) ./ 10; land_at = (1:600) ./ 10, variants = REACH)
    compare("Stiff rate 200, tick every 0.05 s", ticked(Stiff(200.0), 1 // 20), 30.0, (1:600) ./ 20; variants = REACH)
    compare("Stiff rate 200, tick every 0.02 s", ticked(Stiff(200.0), 1 // 50), 30.0, (1:30) ./ 1; variants = REACH)
    compare("Stiff rate 50, no tick, land_at every 0.1 s", free(Stiff(50.0)), 30.0, (1:300) ./ 10; land_at = (1:300) ./ 10, variants = REACH)
end
if scenario == "rest"
    for v in (:today, :asif_clamped, :asif_raw, :asif_pi, :clamped_reach10, :raw_reach10, :raw_reach100, :peer), method in (BS3, DP5)
        VARIANT[] = v
        H_MAX[], H_MIN[] = 1.0, 1e-6
        try
            run = fly(ticked(Rest(), 1 // 10), 100.0; algorithm = method(), h_max = 1, h_min = 1 // 10^6)
            println(rpad(v, 16), method, "  attempts ", run.count[1], "  proposal at the end ", run.control.proposal, "  memory ", run.control.memory)
        catch e
            println(rpad(v, 16), method, "  threw ", first(sprint(showerror, e), 160))
        end
    end
end

if scenario == "sliver"
    S = (:today, :sliver, :raw_reach10)
    compare("VdP loop, tick every 0.1 s, localized event", vdp_loop(1 // 10), 60.0, (1:600) ./ 10; variants = S)
    compare("VdP loop, ticks every 1/10 s and 100/999 s", vdp_two(1 // 10, 100 // 999), 60.0, (1:600) ./ 10; variants = S)
    compare("Kepler e = 0.8, no tick, land_at every 0.1 s", kepler_free(0.8), 30.0, (1:300) ./ 10; land_at = (1:300) ./ 10, variants = S)
    compare("VdP loop, tick every 0.1 s, land_at 1e-7 s before each", vdp_loop(1 // 10; events = false), 60.0, (1:600) ./ 10;
            land_at = (1:600) ./ 10 .- 1e-7, h_min = 1 // 10^9, variants = S)
    compare("Kepler, no tick, land_at pairs 1e-9 s apart every 1 s", kepler_free(0.8), 30.0, 1:30;
            land_at = sort!([1.0:30.0; (1.0:30.0) .+ 1e-9]), h_max = 2, h_min = 1 // 10^10, variants = S)
    compare("Relay-like: VdP loop with event, tick every 0.5 s", vdp_loop(1 // 2), 60.0, (1:120) ./ 2; variants = S)
end

# at rest until `onset`, then a decay whose flow takes a square root of the state
struct Rooted <: AbstractComponent; onset::Float64; rate::Float64; end
x_init(::Rooted) = (a = 1.0,)
y_types(::Rooted) = (p = Float64,)
y_state(::Rooted, (; x)) = (p = x.a,)
x_deriv(c::Rooted, (; x, t)) = (a = t < c.onset ? 0.0 * sqrt(x.a) : -c.rate * sqrt(x.a)^2,)
if scenario == "exposure"
    for gap in (0.01, 0.002), method in (BS3, DP5)
        print("cuts every ", gap, " s to t = 1, ", method, ": throws of 120  ")
        for v in (:today, :sliver, :raw_reach10, :peer)
            VARIANT[] = v
            H_MAX[], H_MIN[] = 1.0, 1e-7
            throws = 0
            for onset in 0.5:0.05:0.95, rate in (2.0, 5.0, 10.0, 20.0), tol in (1e-3, 1e-5, 1e-7)
                try
                    fly(free(Rooted(onset, rate)), 2.0; land_at = collect(gap:gap:1.0), algorithm = method(reltol = tol, abstol = tol / 1000),
                        h_max = 1, h_min = 1 // 10^7)
                catch
                    throws += 1
                end
            end
            print(v, " ", throws, "   ")
        end
        println()
    end
end

# a state relaxing toward 1 and reset to 0 by a localized event at `level`
struct Recharger <: AbstractComponent; level::Float64; end
x_init(::Recharger) = (q = 0.0, w = 1.0, z = 0.0)
m_init(::Recharger) = (count = 0,)
y_types(::Recharger) = (p = Float64,)
y_state(::Recharger, (; x)) = (p = x.q,)
x_deriv(::Recharger, (; x)) = (q = 1.0 - x.q, w = x.z, z = -x.w)
rg(c::Recharger, (; x)) = x.q - c.level
rh(::Recharger, (; x, m)) = (x = (q = 0.0, w = x.w, z = x.z), m = (count = m.count + 1,))
state_events(::Recharger) = (reset = StateEvent(rg, rh; localized = true),)
if scenario == "events"
    for (name, make, stop) in (("recharger, an event every 0.92 s", free(Recharger(0.6)), 200.0),
                               ("recharger, an event every 0.22 s", free(Recharger(0.2)), 200.0),
                               ("recharger every 0.22 s, tick every 0.1 s", ticked(Recharger(0.2), 1 // 10), 200.0),
                               ("VdP loop with its event, tick every 0.5 s", vdp_loop(1 // 2), 200.0))
        println("== ", name)
        for method in (BS3, DP5), tol in (1e-3, 1e-5, 1e-7)
            print("  ", method, " ", tol, ":  ")
            for v in (:today, :peerfix, :sliver, :peer)
                VARIANT[] = v
                H_MAX[], H_MIN[] = 1.0, 1e-7
                run = fly(make, stop; algorithm = method(reltol = tol, abstol = tol / 1000), h_max = 1, h_min = 1 // 10^7,
                          localization_budget = 10^6, localization_abstol = 1e-10)
                print(v, " ", run.count[1], "/", run.count[2], " kept ", v in (:peerfix, :sliver) ? run.count[3] : 0, "   ")
            end
            println()
        end
    end
end
