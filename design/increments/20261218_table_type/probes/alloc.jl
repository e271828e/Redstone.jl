# Allocation probe: a warm `frame!` and the phase bodies, under each backend.
#
#   julia --startup-file=no --project=<tree>/test probes/alloc.jl <tree>
# The sibling increment's probe (20261216_model_stepper/probes/alloc.jl), then a
# paced run with a device that waits and gathers at every publication.
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
println("tree: ", pathof(Redstone))
println("Model fields: ", fieldnames(Model))

struct ProbeRecharger <: AbstractComponent end
Redstone.x_init(::ProbeRecharger) = (q = 0.0,)
Redstone.m_init(::ProbeRecharger) = (count = 0,)
Redstone.y_types(::ProbeRecharger) = (q = Float64,)
Redstone.y_state(::ProbeRecharger, (; x)) = (q = x.q,)
Redstone.x_deriv(::ProbeRecharger, (; x)) = (q = 1.0 - x.q,)
probe_guard(::ProbeRecharger, (; x)) = x.q - 0.6
probe_handler(::ProbeRecharger, (; m)) = (x = (q = 0.0,), m = (count = m.count + 1,))
Redstone.state_events(::ProbeRecharger) = (reset = StateEvent(probe_guard, probe_handler),)

localized() = Group((plant = Plant(), ctl = Gain(4.0), sum = Sum(), a = TickCounter(),
                     r = ProbeRecharger(), s = Stamper(0.3));
                    local_wires = ("ctl/out" => "plant/u", "sum/e" => "ctl/e",
                                   "plant/y" => "sum/b", "plant/y" => "s/sig"),
                    input_wires = "ref" => "sum/a",
                    sample_times = (; a = Absolute(3//32)))
plain() = Group((plant = Plant(), ctl = Gain(4.0), sum = Sum(), a = TickCounter());
                local_wires = ("ctl/out" => "plant/u", "sum/e" => "ctl/e", "plant/y" => "sum/b"),
                input_wires = "ref" => "sum/a",
                sample_times = (; a = Absolute(3//32)))

function body_bytes(model)
    bodies = phase_bodies(model)
    total = 0
    for name in (:sweep_1, :sweep_2, :rhs, :ticks)
        body = bodies[name]
        body(); body(0)
        total += allocated_bytes(body) + allocated_bytes(body, 1)
    end
    total
end

for (name, algorithm) in (("RK4", RK4()), ("Heun", Heun()), ("BS3", BS3(reltol = 1e-6, abstol = 1e-9)))
    for (rig_name, rig) in (("localized", localized), ("plain", plain))
        model = Model(rig(); Δt_frame = 1//32, Δt_base = 1//32, h_min = 1//2^20, algorithm)
        init!(model, set(u = (ref = 0.7,)))
        for k in 1:1100
            frame!(model, k)
        end
        resets_before = rig_name == "localized" ? modes(model, "r").count : 0
        frame_bytes = maximum(allocated_bytes(frame!, model, k) for k in 1101:1200)
        rig_name == "localized" && println("  resets inside the measured frames: ", modes(model, "r").count - resets_before)
        dual = Model(rig(), LinearizeDual; Δt_frame = 1//32, Δt_base = 1//32, h_min = 1//2^20, algorithm)
        println(rpad("$name $rig_name", 16), " frame! max bytes over 1101:1200 = ", frame_bytes,
                ", bodies Float64 = ", body_bytes(model), ", bodies LinearizeDual = ", body_bytes(dual),
                ", localizations so far (r, s) counts = ", rig_name == "localized" ? (modes(model, "r").count, modes(model, "s").count) : "-")
    end
end

# A device that waits for every publication and gathers its reads.
mutable struct Telemetry <: AbstractDevice
    passes::Int
    total::Float64
end
function Redstone.loop(dev::Telemetry, handle)
    while true
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        out = gather(handle, snapshot)
        dev.total += out.y
        dev.passes += 1
    end
    nothing
end
function paced_bytes(seconds)
    sim = Simulation(plain(); Δt_frame = 1//1000)
    dev = Telemetry(0, 0.0)
    attach!(sim, dev, Readout(y = get_output("plant", :y)))
    init!(sim, set(u = (ref = 0.7,)); log_signals = false, log_status = false)
    bytes = allocated_bytes(run!, sim; t_end = seconds, pace = 1.0)
    bytes, dev.passes, latest(sim).frame
end
paced_bytes(0.2); paced_bytes(0.2)
for rep in 1:3
    (b1, p1, f1), (b2, p2, f2) = paced_bytes(0.5), paced_bytes(1.5)
    println("paced run with a device: ", b1, " B over ", f1, " frames (", p1, " passes), ",
            b2, " B over ", f2, " frames (", p2, " passes); slope ",
            round((b2 - b1) / (f2 - f1); digits = 1), " B a frame, ",
            round((b2 - b1) / (p2 - p1); digits = 1), " B a pass")
end
