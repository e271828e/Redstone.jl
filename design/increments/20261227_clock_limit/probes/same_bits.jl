# Run the same models on two trees and compare every clock and state to the bit.
#
#     julia same_bits.jl <master tree> <new tree>
#
# Each tree needs its `Manifest.toml`. Each run writes one line per settled
# boundary, the clock and the state in hexadecimal and the stores as printed, one
# per logged boundary of a simulation, and one of what a warm frame allocates.
if length(ARGS) == 2 && isdir(ARGS[1])
    files = [tempname(), tempname()]
    @sync for (tree, output) in zip(ARGS, files)
        @async run(addenv(`$(Base.julia_cmd()) --startup-file=no --project=$(joinpath(tree, "test")) $(@__FILE__) $output`,
                          "SAME_BITS_TREE" => tree))
    end
    old, new = readlines.(files)
    differing = findall(i -> old[i] != new[i], 1:min(length(old), length(new)))
    println(length(old), " lines on the first tree, ", length(new), " on the second, ",
            length(differing), " differ")
    foreach(i -> println("  ", old[i], "\n  ", new[i]), first(differing, 5))
    cases = count(startswith("case"), old)
    println(cases, " runs; frames that allocate when warm: ",
            count(line -> startswith(line, "bytes") && line != "bytes 0", old), " and ",
            count(line -> startswith(line, "bytes") && line != "bytes 0", new))
    exit(isempty(differing) && length(old) == length(new) ? 0 : 1)
end

include(joinpath(ENV["SAME_BITS_TREE"], "test", "repl.jl"))
using Random, Test
include(joinpath(ENV["SAME_BITS_TREE"], "test", "utils.jl"))
println("runs on ", pkgdir(Redstone))

bits(value::Float64) = string(reinterpret(UInt64, value); base = 16)
bits(value) = join((bits(part) for part in (ForwardDiff.value(value), ForwardDiff.partials(value)...)), "/")

mutable struct BitHooks{M,O} <: FrameHooks
    model::M
    output::O
end
Redstone.frame_top!(::BitHooks) = false
function Redstone.settled!(hooks::BitHooks)
    exec = hooks.model.exec
    println(hooks.output, bits(exec.clock.t), " ", join(bits.(exec.xbuf), " "), " ",
            [store === nothing ? nothing : store[] for store in exec.sstores],
            [store === nothing ? nothing : store[] for store in exec.mstores])
    false
end

# A plant beside ticks off the frame tops, a sawtooth beside the same, three
# events in the steps of one frame, a loop with no events, and ticks alone.
plant_rig(period) = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",),
                          sample_times = (; a = Absolute(period)))
event_rig(period) = Group((; c = Sawtooth(1.0), a = TickCounter()); sample_times = (; a = Absolute(period)))
stamper_rig() = Group((; src = Sawtooth(1.0), s1 = Stamper(0.31), s2 = Stamper(0.335), s3 = Stamper(0.36));
                      local_wires = ("src/q" => "s1/sig", "src/q" => "s2/sig", "src/q" => "s3/sig"))
tick_rig(period) = Group((; a = TickCounter()); sample_times = (; a = Absolute(period)))
const RIGS = [("plant", plant_rig, set(u = (in = 1.0,))), ("events", event_rig, set()),
              ("stampers", _ -> stamper_rig(), set()),
              ("loop", _ -> feedback_model(), set(u = (ref = 0.7,))), ("ticks", tick_rig, set())]
const METHODS = [(RK4(), (;)), (Heun(), (;)), (BS3(reltol = 1e-6, abstol = 1e-8), (; h_min = 1//10^5))]
const UNIX = 1.7980000001e9
const ORIGINS = [0, -3//10, 1//7, -0.3, 86400.0, UNIX]

function same_bits(output)
    rng = Xoshiro(20261227)
    grids = [(1//10, 7//100, 3//100), (1//50, 1//10, nothing), (1//10, 1//40, 1//40), (1//4, 1//3, 1//7)]
    append!(grids, [(rand(rng, 1:9)//rand(rng, (10, 20, 40, 100)), rand(rng, 1:9)//rand(rng, (10, 30, 70)),
                     rand(rng, 1:9)//rand(rng, (50, 90, 110))) for _ in 1:8])
    for (name, rig, point) in RIGS, (algorithm, floor) in METHODS,
        (Δt_frame, period, h_max) in grids, t0 in ORIGINS
        println(output, "case ", (name, nameof(typeof(algorithm)), Δt_frame, period, h_max, t0))
        model = Model(rig(period); Δt_frame, h_max, algorithm, floor...)
        hooks = BitHooks(model, output)
        init!(model, point; t0, hooks)
        foreach(k -> frame!(model, k, hooks), 1:40)
        # warm, so the bytes are the frame's own
        allocated_bytes(frame!, model, 41)
        println(output, "bytes ", sum(k -> allocated_bytes(frame!, model, k), 42:44))
    end
    # A `Dual` model, whose clock is a `Dual`.
    for (algorithm, floor) in METHODS, t0 in ORIGINS
        println(output, "case ", ("dual", nameof(typeof(algorithm)), t0))
        dual = ForwardDiff.Dual{Nothing}(0.7, 1.0)
        model = Model(feedback_model(), typeof(dual); Δt_frame = 1//10, h_max = 3//100, algorithm, floor...)
        hooks = BitHooks(model, output)
        init!(model, set(u = (ref = dual,)); t0, hooks)
        foreach(k -> frame!(model, k, hooks), 1:40)
    end
    # Simulations under every way to say where an advance ends, then a replay.
    for (name, rig, point) in RIGS, (algorithm, floor) in METHODS, t0 in ORIGINS
        println(output, "case ", ("run", name, nameof(typeof(algorithm)), t0))
        sim = Simulation(rig(7//100); Δt_frame = 1//10, h_max = 3//100, algorithm, floor...)
        init!(sim, point; t0)
        counts = (step!(sim; frames = 3), step!(sim; t_plus = 0.45), step!(sim; t_to = Float64(t0) + 1.33))
        run!(sim; t_end = Float64(t0) + 3)
        println(output, "frames ", counts, " ", sim.run.frame)
        kept = series(sim, reads())
        foreach(i -> println(output, bits(kept.t[i]), " ", kept.frame[i]), eachindex(kept.t))
        println(output, bits(latest(sim).t), " ", join(bits.(sim.model.exec.xbuf), " "))
        twin = Simulation(sim.model.deployment)
        replay!(twin, trace(sim))
        run!(twin)
        println(output, bits(latest(twin).t), " ", join(bits.(twin.model.exec.xbuf), " "))
    end
end
open(same_bits, only(ARGS), "w")
