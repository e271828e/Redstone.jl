# B5: the residue's wording. After the cure a branch on an `Int` still speaks for one arm.
# Three cases rendered under today's text and three candidates: `IntPick` artificial, a real
# tangle whose dead chord runs through `IntPick`, and the pinned `PID` artificial case.
#   cd ../classifier_selector && julia --startup-file=no --project=test ../classifier_selector_probes/b5_residue.jl
include(joinpath(pwd(), "test/repl.jl"))
import Redstone.Library: Constant, Fn, PID, Step, Integrator
import Redstone: _namelist, _wirelist, _hop, _modes, _cycle_hint, _BREAK_CYCLE

# Routes `a` while `k == 1`, `b` otherwise; `k` is 0 at the probe point.
struct IntPick <: AbstractComponent end
x_init(::IntPick) = nothing
u_types(::IntPick) = (a = Float64, b = Float64, k = Int)
y_types(::IntPick) = (y = Float64,)
y_direct(::IntPick, (; u)) = (y = u.k == 1 ? u.a : u.b,)

function refusal(model)
    try
        build(model); nothing
    catch err
        err isa DiagnosticError || rethrow()
        only(diagnostics(err))
    end
end

int_loop = Group((; p = IntPick(), g = Gain(1.0), k = Constant(0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/a", "k/y" => "p/k"), input_wires = ("b" => "p/b",))
# `s ↔ g` is real; the chord `s/e → p/a`, `p/y → s/b` is dead at `k = 0` only.
int_tangle = Group((; s = Sum(), g = Gain(1.0), p = IntPick(), k = Constant(0));
    local_wires = ("s/e" => "g/e", "g/out" => "s/a", "s/e" => "p/a", "p/y" => "s/b", "k/y" => "p/k"),
    input_wires = ("b" => "p/b",))
pid_clamp_loop = Group((; reference = Step(t_step = 0.5, after = 5.0),
        controller = PID(Kp = 1.0, Ki = 0.5, Kd = 0.2, Tt = 1.0, tracking = true),
        sat = Fn{Float64}(v -> clamp(v, -1.0, 1.0)), plant = Integrator());
    local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                   "controller/u" => "sat/u", "sat/y" => "controller/v", "sat/y" => "plant/u"))

# W1: the per-hop caveat, as the sampled one, on every dead hop of a member traced
# `:global`, under either verdict; "exactly" dropped.
function message_w1(d)
    head = "algebraic loop among $(_namelist(d.members)): $(_wirelist(d.wires))"
    member_tracing = Dict(d.traced)
    caveat(hop) = get(member_tracing, first(hop), :global) === :sampled ?
        " (on the sampled paths; an untaken branch may still route it)" :
        " (at the probe point's numbers, state and time; a branch on one of them may still route it)"
    modes = replace(_modes(d.traced), "checked exactly from their code" => "traced from their code")
    if d.classification === :real
        sentence = "$head — real: direct dependencies run all the way around it ($modes)"
        for hop in d.dead
            sentence *= "; $(_hop(hop))$(caveat(hop)), a wire the loop does not need"
        end
        return "$sentence; $_BREAK_CYCLE"
    end
    "$head — artificial at port level: $(join((_hop(hop) * caveat(hop) for hop in d.dead), ", ")); " *
        _cycle_hint(d.dead)
end

# W2: one closing sentence on what the trace held, wherever a dead hop is named; the
# per-hop text as today; "exactly" dropped.
const HELD = "the trace held each member's numbers, state and time at the probe point " *
    "and tried every value of each `Bool` and enum (§13.8)"
function message_w2(d)
    today = message(d)
    today = replace(today, "checked exactly from their code" => "traced from their code")
    isempty(d.dead) ? today : "$today; $HELD"
end

# W3: the artificial hint names the third exit: if the hop is routed after all, the loop is
# real and a state breaks it. The real verdict as today but "exactly" dropped.
function message_w3(d)
    today = replace(message(d), "checked exactly from their code" => "traced from their code")
    d.classification === :artificial || return today
    faces = join(unique("`$face`" for (_, face, _) in d.dead), ", ")
    "$today; if $faces reaches the output by a branch on a number, the state or the time, " *
        "the loop is real: $_BREAK_CYCLE"
end

for (label, model) in (("IntPick, loop through a", int_loop), ("tangle, chord through IntPick", int_tangle),
                       ("PID, v from a clamp of u", pid_clamp_loop))
    d = refusal(model)
    println("=== $label: $(d.classification), dead $(d.dead), traced $(d.traced)")
    println("W0 (today): ", message(d))
    println("W1: ", message_w1(d))
    println("W2: ", message_w2(d))
    println("W3: ", message_w3(d))
    println()
end
