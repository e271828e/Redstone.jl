Alternative for autopilot.md, "The loop": define the package's `feedback_wires()` and splat it, as
examples/src/longitudinal.jl does. Rejected (see the report). Replace the `autopilot` block with:

```@example autopilot
feedback_wires() = ("plant/q" => "sensing/q", "plant/θ" => "sensing/θ",
                    "plant/h" => "sensing/h", "plant/V" => "sensing/V",
                    "sensing/q_meas" => "cascade/q_meas", "sensing/θ_meas" => "cascade/θ_meas",
                    "sensing/h_meas" => "cascade/h_meas", "sensing/V_meas" => "cascade/V_meas",
                    "actuators/δe" => "plant/δe", "actuators/δt" => "plant/δt")

autopilot(solution; noise_psd = sensor_noise_psd) =
    Group((; plant = Longitudinal(), sensing = sensing(; noise_psd), cascade = cascade(),
             actuators = actuators(solution), engaged = Constant(true));
          input_wires = ("h_ref" => "cascade/h_ref", "V_ref" => "cascade/V_ref"),
          local_wires = (feedback_wires()..., "engaged/y" => "cascade/engaged",
                         "cascade/δe" => "actuators/δe_cmd", "cascade/δt" => "actuators/δt_cmd"))
```

The TODO-PROSE then needs one more sentence: the wires the later loops share are a function so
chapter 6 can reuse them, which is a forward reference (rule 15) the inline form avoids.
