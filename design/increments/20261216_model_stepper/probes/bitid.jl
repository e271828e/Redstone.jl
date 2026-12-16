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

for (name, algorithm) in algorithms
    # A simulation: root input written mid-run, a checkpoint, more frames, and
    # a restore into a fresh simulation fed the same.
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

    # A bare model, frame by frame, with a model-level checkpoint and restore.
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

    # A model at a Dual, seeded on the root input, frame by frame.
    seed = D8(0.7, ForwardDiff.Partials(ntuple(i -> i == 1 ? 1.0 : 0.0, 8)))
    dual = Model(rig(), D8; kw(algorithm)...)
    init!(dual, set(u = (ref = seed,)))
    dual_hooks = ProbeHooks(dual, "$name dual")
    for k in 1:12
        frame!(dual, k, dual_hooks)
    end
end

open(out, "w") do io
    foreach(l -> println(io, l), lines)
end
open(out * ".meta", "w") do io
    println(io, "pathof = ", src)
    println(io, "Executor fields = ", fieldnames(Redstone.Executor))
    println(io, "Model fields = ", fieldnames(Model))
    println(io, "lines = ", length(lines))
    for (name, _) in algorithms, tag in ("sim", "resumed", "model", "twin", "dual")
        println(io, "$name $tag: ", count(l -> startswith(l, "$name $tag "), lines))
    end
end
println("wrote ", length(lines), " lines from ", src)
