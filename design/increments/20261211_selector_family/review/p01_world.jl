nested() = Group((; a = Group((; plant = Plant(q₀ = SVector(0.4, -0.2)));
                              input_wires = ("ua" => "plant/u",),
                              output_wires = ("plant/y" => "ya", "plant/power" => "pa")),
                    b = Group((; g = Gain(3.0)); input_wires = ("eb" => "g/e",), output_wires = ("g/out" => "ob",)),
                    k = Gain(5.0));
                 input_wires = ("drive" => "a/ua", "kin" => "k/e"),
                 local_wires = ("a/pa" => "b/eb",),
                 output_wires = ("b/ob" => "out", "a/ya" => "alt"))

