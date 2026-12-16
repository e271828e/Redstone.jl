# First-use probe: the first `trim!` and the first `linearize` in a fresh
# process, on a model outside the precompile workload.
#
#   julia --startup-file=no --project=<tree> probes/firstuse.jl <tree>
#
# Prints one line: tree tag, load, first run!, first trim!, first linearize (s).
tree = ARGS[1]
t_load = @elapsed using Redstone
using Redstone: Group, Simulation, init!, set, run!, TrimProblem, reads, get_deriv, trim!,
    linearize, taps, get_state, get_input, get_output
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const L = Redstone.Library

# The same loop behind a chain of N lags, N from ARGS[2], to see whether the cost grows.
N = parse(Int, ARGS[2])
names = [Symbol("lag", i) for i in 1:N]
rig() = Group(merge((
        reference = L.Constant(1.0),
        controller = L.PID(Kp = 3.0, Ki = 1.5, Kd = 0.2),
        actuator = L.FirstOrderLag(τ = 0.1),
        force = L.SumJunction{Float64, 2}(),
        plant = L.StateSpace(A = [0.0 1.0; -2.0 -0.4], B = reshape([0.0, 1.0], 2, 1),
                             C = [1.0 0.0])),
        NamedTuple{Tuple(names)}(Tuple(L.FirstOrderLag(τ = 0.1 + 0.01i) for i in 1:N)));
    local_wires = ("reference/y" => "controller/r", "plant/y" => "controller/y",
                   "controller/u" => "actuator/u", "actuator/y" => "force/in1",
                   "force/y" => "plant/u", "plant/y" => "lag1/u",
                   ("lag$(i)/y" => "lag$(i + 1)/u" for i in 1:(N - 1))...),
    input_wires = ("disturbance" => "force/in2",),
    output_wires = ("plant/y" => "y",))

sim = Simulation(rig(); Δt_frame = 1//100)
t_run = @elapsed begin
    init!(sim, set(u = (disturbance = 0.0,)))
    run!(sim; t_end = 0.5)
end
problem = TrimProblem(
    guess = (d = 0.1,), lower = (d = -5.0,), upper = (d = 5.0,),
    condition = d -> set(u = (disturbance = d.d,)),
    reads = reads(ẋ = get_deriv("actuator")),
    residuals = (r, d) -> (ẋ = r.ẋ,),
    tolerances = (ẋ = 1e-9,))
t_trim = @elapsed trim!(sim, problem; baseline = set(u = (disturbance = 0.0,)))
t_lin = @elapsed linearize(sim, taps(
    x = (lag = get_state("actuator"),),
    u = (d = get_input("", :disturbance),), y = (y = get_output("", :y),)))
println(basename(tree), " N=", N, " ", round(t_load; digits = 3), " ",
        round(t_run; digits = 3), " ", round(t_trim; digits = 3), " ", round(t_lin; digits = 3))
