# First-use probe: the first simulation run and the first device attached and
# run, in a fresh process, on a model outside the precompile workload.
#
#   julia --startup-file=no --project=<tree> probes/firstuse.jl <tree>
#
# Prints one line: tree tag, load, first Simulation+init!+run!, first attach!+init!+run! (s).
tree = ARGS[1]
t_load = @elapsed using Redstone
using Redstone: Group, Simulation, init!, set, run!, attach!, get_output, wait_next_snapshot,
    running, gather, stage!, AbstractDevice, AbstractBinding
import Redstone: loop, is_output, is_input, reads, claims, map_output
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const L = Redstone.Library

# The sibling increment's rig (20261216_model_stepper/probes/firstuse.jl).
rig() = Group((
        reference = L.Constant(1.0),
        controller = L.PID(Kp = 3.0, Ki = 1.5, Kd = 0.2),
        actuator = L.FirstOrderLag(τ = 0.1),
        force = L.SumJunction{Float64, 2}(),
        plant = L.StateSpace(A = [0.0 1.0; -2.0 -0.4], B = reshape([0.0, 1.0], 2, 1),
                             C = [1.0 0.0]));
    local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                   "controller/u" => "actuator/u", "actuator/y" => "force/in1",
                   "force/y" => "plant/u"),
    input_wires = ("disturbance" => "force/in2",),
    output_wires = ("plant/y" => "y",))

# A telemetry-like device: wait, gather, and stage back a function of it.
mutable struct Echo <: AbstractDevice
    passes::Int
end
struct EchoBinding{R<:NamedTuple} <: AbstractBinding
    r::R
end
is_output(::EchoBinding) = true
is_input(::EchoBinding) = true
reads(b::EchoBinding) = b.r
claims(::EchoBinding) = ("disturbance",)
map_output(nt, ::EchoBinding) = nt
function loop(dev::Echo, handle)
    while running(handle)
        snapshot = wait_next_snapshot(handle)
        running(handle) || break
        out = gather(handle, snapshot)
        stage!(handle, "disturbance" => 0.01 * out.y)
        dev.passes += 1
    end
    nothing
end

t_run = @elapsed begin
    sim = Simulation(rig(); Δt_frame = 1//100)
    init!(sim, set(u = (disturbance = 0.0,)))
    run!(sim; t_end = 0.5)
end
dev_sim = Simulation(rig(); Δt_frame = 1//100)
dev = Echo(0)
t_dev = @elapsed begin
    attach!(dev_sim, dev, EchoBinding((y = get_output("", :y),)))
    init!(dev_sim, set(u = (disturbance = 0.0,)))
    run!(dev_sim; t_end = 0.5, pace = 1.0)
end
dev.passes > 0 || error("the device never ran")
println(basename(dirname(tree)), "/", basename(tree), " ", round(t_load; digits = 3), " ",
        round(t_run; digits = 3), " ", round(t_dev; digits = 3))
