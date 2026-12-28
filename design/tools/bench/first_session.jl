# first_session.jl: what a session's first call of each kind compiles that the package image could hold.
# Each call runs on a model, then on a second one of other types, sizes and labels. The second compiles
# what these need, so the difference is code the two share.
using Redstone, StaticArrays

const LIMIT = 100    # ms, from `design/rules/code_rules.md`

# Evaluated in two modules, which gives the two models types of their own. A `%` in the code here and
# below stands for 3 in the first and 4 in the second, in a label or as a size. Neither is a size of
# the workload's, which would read as free.
const SETUP = raw"""
using LinearAlgebra, Redstone, StaticArrays
import Redstone: AbstractBinding, AbstractComponent, AbstractDevice, Absolute, BS3, DP5, Deployment, Group, Heun, Library,
    Model, Rodas5P, Simulation, StateEvent, TrimProblem, at, attach!, binding, build, checkpoint, claims, combine, descriptor,
    detach!, gather, get_deriv, get_input, get_mode, get_output, get_state, init!, input_wires, is_input,
    is_output, linearize, local_wires, loop, m_init, map_input, map_output, output_wires, pace!, pause!, reads,
    replay!, restore!, resume!, run!, running, s_init, s_update, sample_times, series, set, signal, stage!,
    state_events, step!, stop!, taps, trace, trim!, u_types, wait_next_snapshot, warnings, x_deriv, x_init,
    y_feedthrough, y_state, y_types

struct Oscillator <: AbstractComponent; stiffness::Float64; end
x_init(::Oscillator) = SVector(0.0, 0.0)
u_types(::Oscillator) = Float64
y_types(::Oscillator) = Float64
y_state(::Oscillator, (; x)) = x[1]
x_deriv(c::Oscillator, (; x, u)) = SVector(x[2], u - c.stiffness * x[1] - 0.6x[2])

struct Regulator <: AbstractComponent end
s_init(::Regulator) = 0.0
u_types(::Regulator) = (r = Float64, y = Float64)
y_types(::Regulator) = (u = Float64,)
y_feedthrough(::Regulator, (; s, u)) = (u = 2.0 * (u.r - u.y) + s,)
s_update(::Regulator, (; s, u)) = s + 0.02 * (u.r - u.y)

struct Crossings <: AbstractComponent end
x_init(::Crossings) = nothing
m_init(::Crossings) = (count = 0,)
u_types(::Crossings) = Float64
y_types(::Crossings) = (count = Int,)
y_state(::Crossings, (; m)) = (count = m.count,)
state_events(::Crossings) =
    (cross = StateEvent((_, (; u)) -> u > 0.02, (_, (; m)) -> (m = (count = m.count + 1,),); localized = false),)

struct Diverging <: AbstractComponent end
x_init(::Diverging) = (q = 0.0,)
y_types(::Diverging) = (q = Float64,)
y_state(::Diverging, (; x)) = (q = x.q,)
x_deriv(::Diverging, (; t)) = (q = t > 0.05 ? NaN : 1.0,)

struct Panel <: AbstractDevice end
struct Staging <: AbstractBinding end
is_input(::Staging) = true
claims(::Staging) = ("reference%",)
map_input(value::Float64, ::Staging) = (reference% = value,)
struct Watching <: AbstractBinding end
is_output(::Watching) = true
Redstone.reads(::Watching) = (position% = get_output("body/oscillator"), count% = get_output("body/crossings", :count))
map_output(data, ::Watching) = data
const SEEN = Ref{Any}(0)
function loop(::Panel, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        snapshot === nothing && continue
        bound = binding(handle)
        bound isa Watching && (SEEN[] = map_output(gather(handle, snapshot), bound))
        bound isa Staging && stage!(handle, map_input(0.1, bound))
    end
end

model() = Group((regulator = Regulator(), body = Group((oscillator = Oscillator(1.0), crossings = Crossings());
        input_wires = ("force%" => "oscillator/u",), local_wires = ("oscillator/y" => "crossings/u",),
        output_wires = ("oscillator/y" => "position",)));
    input_wires = ("reference%" => "regulator/r",),
    local_wires = ("regulator/u" => "body/force%", "body/position" => "regulator/y"),
    output_wires = ("body/position" => "position",), sample_times = (regulator = Absolute(1//50),))
simulation(; keywords...) = Simulation(model(); h_max = 1//100, keywords...)
condition() = set(u = (reference% = 0.2,))
position() = reads(p% = get_output("body/oscillator"))
shown(artifact) = (sprint(show, MIME"text/plain"(), artifact); nothing)
function failing(fn)
    failure = try fn(); nothing catch err; err end
    failure === nothing && error("the call was meant to fail")
    sprint(showerror, failure)
    nothing
end

sim = simulation()
init!(sim, condition())
run!(sim; t_end = 0.5)

chain = Simulation(Group((first = Oscillator(1.0), second = Oscillator(2.0));
    input_wires = ("force%" => "first/u",), local_wires = ("first/y" => "second/u",)); h_max = 1//100)
init!(chain, set(u = (force% = 0.2,)))
run!(chain; t_end = 0.5)
"""

const CALLS = [
    "a session the workload covers" => raw"""s = simulation(); shown(s); init!(s, condition()); step!(s)
        stage!(s, "reference%" => 0.1); run!(s; t_end = 0.3); shown(s); shown(series(s, position()))""",
    "paced run" => "init!(sim, condition()); run!(sim; pace = 1, t_end = 0.05)",
    "pause, resume, pace" => raw"""init!(sim, condition()); task = Threads.@spawn run!(sim; pace = 1); sleep(0.05)
        pause!(sim); sleep(0.02); resume!(sim); pace!(sim, 2); sleep(0.05); stop!(sim); wait(task)""",
    "device that stages" => "s = simulation(); attach!(s, Panel(), Staging()); init!(s, condition()); run!(s; t_end = 0.3)",
    "device that reads" => "s = simulation(); attach!(s, Panel(), Watching()); init!(s, condition()); run!(s; t_end = 0.3)",
    "detach!" => "s = simulation(); panel = Panel(); attach!(s, panel, Staging()); detach!(s, panel)",
    "selected log" => raw"""init!(sim, condition(); log_signals = position(), log_every = 2); run!(sim; t_end = 0.3)
        series(sim, position())""",
    "gather" => raw"""gather(sim, reads(p% = get_output("body/oscillator"), x% = get_state("body/oscillator", "[1]"),
        n% = get_mode("body/crossings", :count)))""",
    "trim!" => raw"""shown(trim!(chain, TrimProblem(guess = (r% = 0.1,), lower = (r% = -1.0,), upper = (r% = 1.0,),
        condition = d -> combine(set(u = (force% = d.r%,)), at("first", set(x = SVector(d.r%, 0.0)))),
        reads = reads(a% = get_deriv("first", "[2]")), residuals = (v, d) -> (a% = v.a% - 0.1,), tolerances = (a% = 1e-9,))))""",
    "linearize" => raw"""shown(linearize(chain, taps(x = (q% = get_state("first", "[1]"), v% = get_state("first", "[2]")),
        u = (f% = get_input("", :force%),), y = (p% = get_output("first"),))))""",
    "linearize about a condition" => raw"""linearize(chain, taps(x = (q% = get_state("first", "[1]"),),
        u = (f% = get_input("", :force%),), y = (p% = get_output("second"),)); about = set(u = (force% = 0.1,)))""",
    "Model and step!" => "m = Model(model(); h_max = 1//100); init!(m, condition()); step!(m); shown(m)",
    "Deployment, shown" => "d = Deployment(model(); h_max = 1//100); shown(d); warnings(d)",
    "descriptor of a build" => "descriptor(build(model()))",
    "descriptor of a deployment" => "descriptor(Deployment(model(); h_max = 1//100))",
    "BS3" => "s = simulation(algorithm = BS3()); init!(s, condition()); run!(s; t_end = 0.3)",
    "DP5" => "s = simulation(algorithm = DP5()); init!(s, condition()); run!(s; t_end = 0.3)",
    "Rodas5P" => "s = simulation(algorithm = Rodas5P()); init!(s, condition()); run!(s; t_end = 0.3)",
    "h_max_start" => "s = simulation(h_max_start = 1//1000, algorithm = BS3()); init!(s, condition()); run!(s; t_end = 0.3)",
    "Heun" => "s = simulation(algorithm = Heun()); init!(s, condition()); run!(s; t_end = 0.3)",
    "land_at" => "init!(sim, condition(); land_at = 0:0.1:0.3); run!(sim; t_end = 0.3)",
    "replay, checkpoint, restore" => raw"""init!(sim, condition()); run!(sim; t_end = 0.2); recorded = trace(sim)
        shown(recorded); saved = checkpoint(sim); shown(saved); replay!(sim, recorded); run!(sim); restore!(sim, saved)""",
    "error: unknown wire" => raw"""failing(() -> build(Group((oscillator = Oscillator(1.0),); input_wires = ("f" => "oscillator/uu",))))""",
    "error: algebraic loop" => raw"""failing(() -> build(Group((a = Library.SumJunction{Float64, 1}(),
        b = Library.SumJunction{Float64, 1}()); local_wires = ("a/y" => "b/in1", "b/y" => "a/in1"))))""",
    "error: no input value" => "failing(() -> init!(simulation()))",
    "error: unknown path" => raw"""failing(() -> signal(sim, "body/oscilator"))""",
    "error: unknown read" => raw"""failing(() -> series(sim, reads(p% = get_output("body/oscilator"))))""",
    "error: non-finite state" => raw"""s = Simulation(Group((diverging = Diverging(),)); h_max = 1//100); init!(s)
        failing(() -> run!(s; t_end = 0.3))""",
    "library: StateSpace" => raw"""build(Library.StateSpace(A = -Matrix(1.0I, %, %), B = ones(%, 2), C = ones(1, %)))""",
    "library: DiscreteStateSpace" => raw"""build(Library.DiscreteStateSpace(A = Matrix(0.5I, %, %), B = ones(%, 2), C = ones(1, %)))""",
    "library: Integrator, Source" => raw"""build(Group((source% = Library.Source(t -> sin(%t)), integrator% = Library.Integrator());
        local_wires = ("source%/y" => "integrator%/u",)))""",
    "library: discrete blocks" => raw"""build(Group((a% = Library.DiscreteIntegrator(), b% = Library.Delay(K = % + 1),
        c% = Library.Discretized(Library.TransferFunction(num = (1.0,), den = (ntuple(_ -> 1.0, % + 1)..., 1.0))));
        input_wires = ("u" => ("a%/u", "b%/u", "c%/u"),),
        sample_times = (a% = Absolute(1//50), b% = Absolute(1//50), c% = Absolute(1//50))))""",
    "library: LQR trackers" => raw"""Library.LQRTracker(K_fbk = ones(2, %), K_fwd = ones(2, 2))
        Library.DiscreteLQRTracker(K_fbk = ones(2, %), K_fwd = ones(2, 2))""",
    "library: Pack, Unpack, Fn" => raw"""build(Group((p% = Library.Pack{Float64, %}(), q% = Library.Unpack{Float64, %}(),
        f% = Library.Fn{Float64}(abs)); local_wires = ("p%/y" => "q%/u",),
        input_wires = ("u" => (ntuple(i -> "p%/in$i", %)..., "f%/u"),)))""",
]

module First end
module Second end

"""
Milliseconds spent compiling while `code` runs in `scope`, with `id` for each `%`. A call that throws
ends the script.
"""
function compile_ms(scope::Module, id::Int, code::String)
    before = Base.cumulative_compile_time_ns()[1]
    Base.include_string(scope, replace(code, "%" => id))
    (Base.cumulative_compile_time_ns()[1] - before) / 1e6
end

function main()
    println(rpad("call, ms compiling", 32), lpad("first", 7), lpad("second", 8), lpad("shared", 8))
    total = 0.0
    for (name, code) in ["setup, first build to first run" => SETUP; CALLS]
        first_ms, second_ms = compile_ms(First, 3, code), compile_ms(Second, 4, code)
        shared = max(0.0, first_ms - second_ms)
        total += shared
        println(rpad(name, 32), lpad(round(Int, first_ms), 7), lpad(round(Int, second_ms), 8), lpad(round(Int, shared), 8),
                shared > LIMIT ? " *" : "")
    end
    println(rpad("total shared", 47), lpad(round(Int, total), 8))
end

Base.cumulative_compile_timing(true)
main()
