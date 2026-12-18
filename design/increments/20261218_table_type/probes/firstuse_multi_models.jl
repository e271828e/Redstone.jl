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

