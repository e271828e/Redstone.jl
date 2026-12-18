# Per-model first-use probe: the first Simulation + init! + run! of three
# structurally different models in one fresh process.
#
#   julia --startup-file=no --project=<tree> probes/firstuse_multi.jl <tree>
#
# A and B hold Float64 leaves only, so they share one table type; C adds a
# Bool output, a table type of its own. Prints: tree, A, B, C (s), and
# whether A and B share their table type.
tree = ARGS[1]
using Redstone
using Redstone: Group, Simulation, init!, set, run!
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
const L = Redstone.Library

model_a() = Group((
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

model_b() = Group((
        reference = L.Constant(0.5),
        integral = L.Integrator(),
        plant = L.TransferFunction(num = (2.0,), den = (1.0, 0.8, 2.0)),
        sensor = L.FirstOrderLag(τ = 0.02));
    local_wires = ("reference/y" => "integral/u", "integral/y" => "plant/u",
                   "plant/y" => "sensor/u"))

model_c() = Group((
        source = L.TransferFunction(num = (1.0,), den = (1.0, 0.3, 1.0)),
        drive = L.Constant(1.0),
        alarm = L.Comparator(threshold = 0.8));
    local_wires = ("drive/y" => "source/u", "source/y" => "alarm/u"))

first_run(root, condition) = @elapsed begin
    sim = Simulation(root; Δt_frame = 1//100)
    init!(sim, condition)
    run!(sim; t_end = 0.5)
end
t_a = first_run(model_a(), set(u = (disturbance = 0.0,)))
t_b = first_run(model_b(), set())
t_c = first_run(model_c(), set())
table_type(root) = typeof(Simulation(root; Δt_frame = 1//100).model.exec.table)
println(basename(tree), " ", round(t_a; digits = 3), " ", round(t_b; digits = 3), " ",
        round(t_c; digits = 3), " shared_ab=", table_type(model_a()) === table_type(model_b()),
        " shared_ac=", table_type(model_a()) === table_type(model_c()))
