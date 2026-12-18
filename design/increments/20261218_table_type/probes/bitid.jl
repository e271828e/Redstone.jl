# Bit-identity probe: dumps trajectories bit for bit from one tree.
#
#   julia --startup-file=no --project=<tree>/test probes/bitid.jl <tree> <out>
#
# The body goes to <out>, one value per line as its bits, and the tree's
# identity (pathof, the executor's and model's fields) to <out>.meta.
tree, out = ARGS[1], ARGS[2]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))

src = pathof(Redstone)
startswith(realpath(src), realpath(tree)) || error("loaded $src, not from $tree")

struct ProbeRecharger <: AbstractComponent end
Redstone.x_init(::ProbeRecharger) = (q = 0.0,)
Redstone.m_init(::ProbeRecharger) = (count = 0,)
Redstone.y_types(::ProbeRecharger) = (q = Float64,)
Redstone.y_state(::ProbeRecharger, (; x)) = (q = x.q,)
Redstone.x_deriv(::ProbeRecharger, (; x)) = (q = 1.0 - x.q,)
probe_guard(::ProbeRecharger, (; x)) = x.q - 0.6
probe_handler(::ProbeRecharger, (; m)) = (x = (q = 0.0,), m = (count = m.count + 1,))
Redstone.state_events(::ProbeRecharger) = (reset = StateEvent(probe_guard, probe_handler),)

# A feedback loop with a root input, a tick at 3/32 s off the frame tops, a
# nonlinear localized reset, and a stamper localized on the plant's output.
rig() = Group((plant = Plant(), ctl = Gain(4.0), sum = Sum(), a = TickCounter(),
               r = ProbeRecharger(), s = Stamper(0.3));
              local_wires = ("ctl/out" => "plant/u", "sum/e" => "ctl/e",
                             "plant/y" => "sum/b", "plant/y" => "s/sig"),
              input_wires = "ref" => "sum/a",
              sample_times = (; a = Absolute(3//32)))

const lines = String[]
bits(v::Float64) = string(reinterpret(UInt64, v); base = 16)
bits(v::ForwardDiff.Dual) = join([bits(ForwardDiff.value(v)); bits.(collect(ForwardDiff.partials(v)))], ",")
bits(v::Integer) = string(v)
bits(v::Bool) = string(Int(v))
bits(v) = string(v)
dump_value!(tag, v::AbstractArray) = foreach(x -> dump_value!(tag, x), v)
dump_value!(tag, v::Union{Tuple,NamedTuple}) = foreach(x -> dump_value!(tag, x), values(v))
dump_value!(tag, v) = push!(lines, string(tag, " ", bits(v)))

function dump_log!(tag, sim)
    cells = logged_cells(sim)           # every cell of every retained boundary
    for i in eachindex(cells.t)
        dump_value!(tag * " t", cells.t[i])
        push!(lines, "$tag fb $(cells.frame[i]) $(cells.boundary[i])")
        for (name, column) in pairs(cells.columns)
            dump_value!(tag * " $name", column[i])
        end
    end
end

function dump_model!(tag, model)
    dump_value!(tag * " clock", model.exec.clock.t)
    dump_value!(tag * " x", model.exec.xbuf)
    for path in ("plant", "r")
        dump_value!(tag * " $path", state(model, path))
    end
    dump_value!(tag * " a", state(model, "a"))
    dump_value!(tag * " s", modes(model, "s"))
    dump_value!(tag * " r_m", modes(model, "r"))
end

mutable struct ProbeHooks{M} <: FrameHooks
    model::M
    tag::String
end
Redstone.frame_top!(::ProbeHooks) = false
Redstone.settled!(hooks::ProbeHooks) = (dump_model!(hooks.tag, hooks.model); false)

algorithms = (("RK4", RK4()), ("Heun", Heun()), ("BS3", BS3(reltol = 1e-6, abstol = 1e-9)))
kw(algorithm) = (Δt_frame = 1//8, Δt_base = 1//32, h_min = 1//2^20, algorithm)

# The sibling increment's paths (20261216_model_stepper/probes/bitid.jl), then the
# periphery's: a device staging and gathering through its handle from the
# calling task, and a stop request ending a run at a localized `t*`.
for (name, algorithm) in algorithms
    sim = Simulation(rig(); kw(algorithm)...)
    init!(sim, set(u = (ref = 0.7,)); log_max = Inf)
    step!(sim; frames = 5)
    stage!(sim, "ref" => 1.0)
    step!(sim; frames = 5)
    cp = checkpoint(sim)
    feed!(s) = (stage!(s, "ref" => -0.4); step!(s; frames = 4);
                stage!(s, "ref" => 0.55); step!(s; frames = 6))
    feed!(sim)
    dump_log!("$name sim", sim)
    resumed = Simulation(rig(); kw(algorithm)...)
    restore!(resumed, cp)
    feed!(resumed)
    dump_log!("$name resumed", resumed)

    model = Model(rig(); kw(algorithm)...)
    init!(model, set(u = (ref = 0.8,)))
    hooks = ProbeHooks(model, "$name model")
    for k in 1:8
        frame!(model, k, hooks)
    end
    model_state = checkpoint(model)
    for k in 9:14
        frame!(model, k, hooks)
    end
    twin = Model(rig(); kw(algorithm)...)
    restore!(twin, model_state)
    twin_hooks = ProbeHooks(twin, "$name twin")
    for k in 9:14
        frame!(twin, k, twin_hooks)
    end

    seed = D8(0.7, ForwardDiff.Partials(ntuple(i -> i == 1 ? 1.0 : 0.0, 8)))
    dual = Model(rig(), D8; kw(algorithm)...)
    init!(dual, set(u = (ref = seed,)))
    dual_hooks = ProbeHooks(dual, "$name dual")
    for k in 1:12
        frame!(dual, k, dual_hooks)
    end

    # Through a handle: the device stages the root input and gathers its reads
    # off each snapshot, from the calling task, frame by frame.
    dev_sim = Simulation(rig(); kw(algorithm)...)
    writer = attach!(dev_sim, Pad("w"), Enumerated("ref"))
    reader = attach!(dev_sim, Pad("r"), Readout(y = get_output("plant", :y), n = get_output("a", :n)))
    init!(dev_sim, set(u = (ref = 0.0,)); log_max = Inf)
    for k in 1:16
        stage!(writer, "ref" => 0.1 * k)
        step!(dev_sim)
        snapshot = wait_next_snapshot(reader)
        push!(lines, "$name dev fb $(snapshot.frame) $(snapshot.boundary)")
        dump_value!("$name dev t", snapshot.t)
        dump_value!("$name dev gather", gather(reader, snapshot))
    end
    dump_log!("$name dev", dev_sim)

    # A stop request at a localized crossing ends the run at its `t*`.
    stop_sim = Simulation(overloaded(); Δt_frame = 1//10, h_min = 1//2^20, algorithm)
    init!(stop_sim; log_max = Inf)
    run!(stop_sim; t_end = 5.0)
    record = termination(stop_sim)
    push!(lines, "$name stop source $(record.source)")
    dump_value!("$name stop t", record.t)
    dump_log!("$name stop", stop_sim)
end

open(out, "w") do io
    foreach(l -> println(io, l), lines)
end
open(out * ".meta", "w") do io
    println(io, "pathof = ", src)
    println(io, "Simulation parameters = ", Base.unwrap_unionall(Simulation).parameters)
    println(io, "DeviceHandle parameters = ", Base.unwrap_unionall(Redstone.DeviceHandle).parameters)
    println(io, "lines = ", length(lines))
    for (name, _) in algorithms, tag in ("sim", "resumed", "model", "twin", "dual", "dev", "stop")
        println(io, "$name $tag: ", count(l -> startswith(l, "$name $tag "), lines))
    end
end
println("wrote ", length(lines), " lines from ", src)
