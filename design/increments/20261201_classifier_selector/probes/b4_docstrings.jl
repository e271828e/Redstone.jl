# B4: the docstrings of `DiscretePID` and `DiscreteLQRTracker` promise a real cycle for a
# tracking input computed memorylessly from the component's own `u`. Here that input passes
# through a `Select` whose probe-point value picks the other arm. Run before and after the cure:
#   cd ../classifier_selector && julia --startup-file=no --project=test ../classifier_selector_probes/b4_docstrings.jl
include(joinpath(pwd(), "test/repl.jl"))
import Redstone.Library: Constant, UnitDelay, Select, Switch, Fn, PID, DiscretePID, LQRTracker,
    DiscreteLQRTracker, StateSpace

@enum Who PILOT AUTO

function refusal(model)
    try
        build(model); nothing
    catch err
        err isa DiagnosticError || rethrow()
        only(diagnostics(err))
    end
end

show_verdict(label, d) = println(rpad(label, 40), d === nothing ? "BUILDS" :
    "$(d.classification), dead $(d.dead), traced $(d.traced)")

# controller/u → sat → s/AUTO, s/y → controller/v; `s` picks `PILOT` at the probe point.
pid_select_loop(controller) =
    Group((; k = Constant(PILOT), s = Select{Float64, Who}(), controller = controller,
             sat = Fn{Float64}(v -> clamp(v, -1.0, 1.0)));
          input_wires = ("pilot" => "s/PILOT", "r" => "controller/r", "y" => "controller/y"),
          local_wires = ("k/y" => "s/select", "controller/u" => "sat/u", "sat/y" => "s/AUTO",
                         "s/y" => "controller/v"))

tracker_plant() = StateSpace(A = [0 1; -2 -3], B = [1 0; 0 1], C = [1 0; 0 1])
gains = (K_fbk = [1.0 0; 0 1], K_fwd = [1.0 -1; 2 4], K_int = [0.5 0; 0 0.25], Tt = 1.0)
V2 = SVector{2, Float64}

# The tracker's `v` through a selector picking `PILOT`; `z_ref` likewise in the second form.
function tracker_select_loop(controller, name)
    wires = Pair{String, String}[
        "plant/y" => "controller/x", "plant/y" => "controller/z", "controller/u" => "plant/u",
        "k/y" => "s/select", "controller/u" => "feedback/u", "feedback/y" => "s/AUTO",
        "s/y" => "controller/$name"]
    name === :v && push!(wires, "reference/y" => "controller/z_ref")
    Group((plant = tracker_plant(), controller = controller, reference = Constant(SVector(1.0, 0.5)),
           k = Constant(PILOT), s = Select{V2, Who}(),
           feedback = Fn{V2}(name === :v ? (u -> clamp.(u, -1.0, 1.0)) : identity));
          input_wires = ("pilot" => "s/PILOT",), local_wires = Tuple(wires))
end

pid_gains = (Kp = 1.0, Ki = 0.5, Kd = 0.2, Tt = 1.0, tracking = true)
show_verdict("DiscretePID, v through Select", refusal(pid_select_loop(DiscretePID(; pid_gains...))))
show_verdict("PID, v through Select", refusal(pid_select_loop(PID(; pid_gains...))))
show_verdict("DiscreteLQRTracker, v through Select",
             refusal(tracker_select_loop(DiscreteLQRTracker(; gains..., tracking = true), :v)))
show_verdict("DiscreteLQRTracker, z_ref through Select",
             refusal(tracker_select_loop(DiscreteLQRTracker(; gains...), :z_ref)))
show_verdict("LQRTracker, z_ref through Select",
             refusal(tracker_select_loop(LQRTracker(; gains...), :z_ref)))
show_verdict("LQRTracker, v through Select",
             refusal(tracker_select_loop(LQRTracker(; gains..., tracking = true), :v)))
d = refusal(pid_select_loop(DiscretePID(; pid_gains...)))
d === nothing || println("\n", message(d))
