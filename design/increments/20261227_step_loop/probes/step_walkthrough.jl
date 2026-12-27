# The figures of `design/companions/step_walkthrough.md`: the step of sections 1 to 3 under
# `RK4`, and the steps of section 5 under `BS3` with every attempt recorded.
# From the repo's root: julia --startup-file=no --project=test <this file>
using Redstone, Redstone.Library
import Redstone: AbstractAlgorithm, AbstractComponent, AbstractStepper, BS3, Group, Model, Simulation,
    StateEvent, attempt!, bind_stepper, checkpoint_stepper, discontinuity!, end_point, init!, latest,
    m_init, modes, propose, proposes, reset_stepper!, restore_stepper!, s_init, s_update, set, signal,
    stage!, start_point, state, state_events, step!, u_types, x_deriv, x_init, y_feedthrough, y_state,
    y_types

# --- the components --------------------------------------------------------------

"""A lag on its input whose localized guard watches its output rise through `level`."""
struct Watched <: AbstractComponent
    τ::Float64
    level::Float64
end
x_init(::Watched) = 0.0
m_init(::Watched) = (count = 0,)
u_types(::Watched) = Float64
y_types(::Watched) = Float64
y_state(::Watched, (; x)) = x
x_deriv(c::Watched, (; x, u)) = (u - x) / c.τ
rises(c::Watched, (; x)) = x - c.level
counts(::Watched, (; m)) = (m = (count = m.count + 1,),)
state_events(::Watched) = (cross = StateEvent(rises, counts; localized = true),)

"""A damped oscillator driven by a force."""
struct Oscillator <: AbstractComponent end
x_init(::Oscillator) = (p = 0.0, v = 0.0)
u_types(::Oscillator) = Float64
y_types(::Oscillator) = Float64
y_state(::Oscillator, (; x)) = x.p
x_deriv(::Oscillator, (; x, u)) = (p = x.v, v = u - x.v - 10x.p)

"""A discrete proportional controller, which counts its ticks."""
struct Proportional <: AbstractComponent
    K::Float64
end
s_init(::Proportional) = 0
u_types(::Proportional) = (r = Float64, y = Float64)
y_types(::Proportional) = Float64
y_feedthrough(c::Proportional, (; u)) = c.K * (u.r - u.y)
s_update(::Proportional, (; s)) = s + 1

# --- a method that records its attempts ------------------------------------------

"""`BS3` with a record `(t, h, scaled error, accepted, next proposal)` of every attempt."""
struct Recorded <: AbstractAlgorithm
    method::BS3
end
struct Recorder{S} <: AbstractStepper
    stepper::S
    attempts::Vector{NamedTuple}
end
proposes(::Recorded) = true
bind_stepper(algorithm::Recorded, ::Type{T}, n_x::Int) where {T} =
    Recorder(bind_stepper(algorithm.method, T, n_x), NamedTuple[])
propose(r::Recorder) = propose(r.stepper)
start_point(r::Recorder) = start_point(r.stepper)
end_point(r::Recorder) = end_point(r.stepper)
checkpoint_stepper(r::Recorder) = checkpoint_stepper(r.stepper)
restore_stepper!(r::Recorder, carried) = restore_stepper!(r.stepper, carried)
reset_stepper!(r::Recorder) = reset_stepper!(r.stepper)
discontinuity!(r::Recorder) = discontinuity!(r.stepper)
function attempt!(r::Recorder, model::Model, h)
    t, memory = model.exec.clock.t, r.stepper.control.memory
    accepted = attempt!(r.stepper, model, h)
    push!(r.attempts, (; t, h, memory, error = Redstone._scaled_error(r.stepper, Float64(h)), accepted,
                       proposal = propose(r.stepper)))
    accepted
end

boundaries!(times, sim) = (snapshot = latest(sim); push!(times, (snapshot.boundary, snapshot.t)))

# --- sections 1 to 3: `RK4` over a base tick of 40 ms ------------------------------

println("== RK4, h_max = 1//100, Δt_base = 1//25")
loop() = Group((; plant = Watched(0.2, 0.5), ctl = Proportional(2.0));
               input_wires = ("ref" => "ctl/r",), local_wires = ("ctl/y" => "plant/u", "plant/y" => "ctl/y"))
sim = Simulation(loop(); h_max = 1//100, Δt_base = 1//25)
init!(sim, set(u = (ref = 1.0,)))
for step in 1:9
    before = latest(sim).boundary
    step!(sim)
    snapshot = latest(sim)
    position = sim.model.position
    println("step $step ends at $(snapshot.t): $(snapshot.boundary - before) boundaries, ticks $(state(sim, "ctl")), " *
            "events $(modes(sim, "plant").count), position ", (position.start, position.due, position.steps, position.i))
end
flight = Redstone.series(sim, Redstone.reads(y = Redstone.get_output("plant", :y), u = Redstone.get_output("ctl", :y)))
foreach(println, zip(flight.t, flight.y, flight.u))

# --- section 5: `BS3`, a reference that steps at 0.6 s -----------------------------

function flown(; algorithm)
    root = Group((; lag = Watched(0.05, 0.75), plant = Oscillator(), ctl = Proportional(5.0));
                 input_wires = ("ref" => "lag/u",),
                 local_wires = ("lag/y" => "ctl/r", "plant/y" => "ctl/y", "ctl/y" => "plant/u"))
    sim = Simulation(root; h_max = 1//10, Δt_base = 1//20, h_min = 1//10_000, algorithm)
    init!(sim, set(u = (ref = 0.5,)))
    step!(sim; t_until = 0.6)
    sim, latest(sim).boundary
end
function follow!(sim)
    steps = 0
    while latest(sim).t < 0.7 - 1e-9
        before = latest(sim).boundary
        step!(sim)
        steps += 1
        println("  step $steps ends at $(latest(sim).t), $(latest(sim).boundary - before) boundaries, events ",
                modes(sim, "lag").count)
    end
    steps
end
println("== BS3")
sim, before = flown(algorithm = Recorded(BS3(reltol = 1e-4, abstol = 1e-7)))
recorder = sim.model.stepper
println("proposal and memory at 0.6: ", checkpoint_stepper(recorder), " at ", latest(sim).t)
n_before = length(recorder.attempts)
stage!(sim, "ref" => 1.0)
steps = follow!(sim)
for a in recorder.attempts[n_before+1:end]
    println("  ", map(v -> v isa Float64 ? round(v; sigdigits = 6) : v, a))
end
attempts = recorder.attempts[n_before+1:end]
println("steps $steps, attempts $(length(attempts)), rejected $(count(a -> !a.accepted, attempts)), " *
        "snapshots $(latest(sim).boundary - before), exact crossing $(0.6 + 0.05log(2))")
println("t: ", filter(≥(0.6), Redstone.series(sim, Redstone.reads(y = Redstone.get_output("lag", :y))).t))
println("== RK4 on the same model")
sim, before = flown(algorithm = Redstone.RK4())
stage!(sim, "ref" => 1.0)
follow!(sim)
println("snapshots $(latest(sim).boundary - before), t: ",
        filter(≥(0.6), Redstone.series(sim, Redstone.reads(y = Redstone.get_output("lag", :y))).t))
