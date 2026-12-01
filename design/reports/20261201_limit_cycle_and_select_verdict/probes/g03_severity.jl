# Finding 2: what the verdict costs. A selector between a pilot's value and half its own output:
# under AUTO the loop reads y = 0.5 y. Run from the worktree:
# julia --startup-file=no --project=test ../tutorial_4_inv_probes/g03_severity.jl
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_inv"
include(joinpath(WT, "test/repl.jl"))
import Redstone.Library: Constant, UnitDelay

@enum Who PILOT AUTO
half() = Fn{Float64}(v -> 0.5v)
outcome(model) = try
    build(model); "BUILDS"
catch err
    err isa DiagnosticError || rethrow()
    join((string(nameof(typeof(d)), ": ", message(d)) for d in diagnostics(err)), "\n   ")
end

closed(start) = Group((; latch = UnitDelay(start), s = Select{Float64, Who}(), g = half());
                      input_wires = ("pilot" => "s/PILOT", "mode" => "latch/u"),
                      local_wires = ("latch/y" => "s/select", "g/y" => "s/AUTO", "s/y" => "g/u"), output_wires = ("s/y" => "y",))
println("== 1. the loop closed, the latch starting at PILOT:\n   ", outcome(closed(PILOT)))
println("== 2. the same wiring, the latch starting at AUTO:\n   ", outcome(closed(AUTO)))

# The hint's second exit read literally: the wire into `AUTO` dropped.
narrowed = Group((; latch = UnitDelay(PILOT), s = Select{Float64, Who}(), g = half());
                 input_wires = ("pilot" => "s/PILOT", "mode" => "latch/u"),
                 local_wires = ("latch/y" => "s/select", "s/y" => "g/u"), output_wires = ("s/y" => "y",))
println("== 3. the hint's `narrow`, the wire into AUTO dropped:\n   ", outcome(narrowed))

# The remedy the real verdict names: a unit delay in the loop.
delayed = Group((; latch = UnitDelay(PILOT), s = Select{Float64, Who}(), g = half(), hold = UnitDelay(0.0));
                input_wires = ("pilot" => "s/PILOT", "mode" => "latch/u"),
                local_wires = ("latch/y" => "s/select", "g/y" => "hold/u", "hold/y" => "s/AUTO", "s/y" => "g/u"),
                output_wires = ("s/y" => "y",))
println("== 4. a unit delay in the loop: ", outcome(delayed))
sim = Simulation(delayed; Δt_frame = 1//10, Δt_base = 1//10)
init!(sim, set(u = (pilot = 8.0, mode = PILOT)))
step!(sim; frames = 3)
stage!(sim, "mode" => AUTO)
step!(sim; frames = 8)
log = series(sim, reads(y = get_output_face(:y), mode = get_output("latch", "")))
println("   t:    ", log.t)
println("   mode: ", log.mode)
println("   y:    ", log.y)
