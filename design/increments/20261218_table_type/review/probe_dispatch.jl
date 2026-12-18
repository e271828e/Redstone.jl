# Charter Q4: a user's loop narrowed on nothing, the binding, the binding and
# the reads; check_device on a loopless device. Run on both trees.
#   julia --startup-file=no --project=<tree>/test probe_dispatch.jl <tree>
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
using Test
include(joinpath(tree, "test", "utils.jl"))
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const R = Redstone
println("tree: ", pathof(Redstone))

chain() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"), input_wires = ("u" => "p/u",))

mutable struct Untyped <: AbstractDevice; hit::Threads.Atomic{Int}; end
mutable struct OnHandle <: AbstractDevice; hit::Threads.Atomic{Int}; end
mutable struct OnBinding <: AbstractDevice; hit::Threads.Atomic{Int}; end
mutable struct OnBindingReads <: AbstractDevice; hit::Threads.Atomic{Int}; end
mutable struct OnBindingNoReads <: AbstractDevice; hit::Threads.Atomic{Int}; end
mutable struct NoLoop <: AbstractDevice; hit::Threads.Atomic{Int}; end
loop(d::Untyped, h) = (d.hit[] += 1; nothing)
loop(d::OnHandle, h::DeviceHandle) = (d.hit[] += 1; nothing)
loop(d::OnBinding, h::DeviceHandle{<:Readout}) = (d.hit[] += 1; nothing)
loop(d::OnBindingReads, h::DeviceHandle{<:Readout,<:R.Reader}) = (d.hit[] += 1; nothing)
loop(d::OnBindingNoReads, h::DeviceHandle{<:Enumerated,Nothing}) = (d.hit[] += 1; nothing)

for (dev, b) in ((Untyped(Threads.Atomic{Int}(0)), Readout(y = get_output("p", :y))),
                 (OnHandle(Threads.Atomic{Int}(0)), Readout(y = get_output("p", :y))),
                 (OnBinding(Threads.Atomic{Int}(0)), Readout(y = get_output("p", :y))),
                 (OnBindingReads(Threads.Atomic{Int}(0)), Readout(y = get_output("p", :y))),
                 (OnBindingNoReads(Threads.Atomic{Int}(0)), Enumerated()),
                 (NoLoop(Threads.Atomic{Int}(0)), Readout(y = get_output("p", :y))))
    sim = Simulation(chain(); Δt_frame = 1//100)
    outcome = try
        h = attach!(sim, dev, b)
        init!(sim, set(u = (u = 1.0,)))
        run!(sim; t_end = 0.2)
        "attached, loop ran $(dev.hit[]) times, handle $(nameof(typeof(h))) with $(length(typeof(h).parameters)) params"
    catch err
        err isa R.DiagnosticError ? "refused: $((err.carried isa Vector ? first(err.carried) : err.carried).reason)" : "threw $(typeof(err)): $(sprint(showerror, err))"[1:min(end, 300)]
    end
    println(rpad(string(nameof(typeof(dev))), 18), outcome)
end
