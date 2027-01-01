# The faults that the pins of the two-loop pitch hold and of the cascade's retune should catch.
F = "examples/src/longitudinal.jl"
HOLD = "Group((; plant = Longitudinal(), θ_ctl = pid(Kp = 2.0, Ki = 0.5), q_ctl = pid(Kp = 0.4, Ki = 1.2),"


def mutant(name, *edits):
    return dict(name=name, script="examples_suite.jl", edits=[(F, *e) for e in edits])


MUTANTS = [
    mutant("cascade_old_rate_gains", ("q_ctl = pid(Kp = 0.4, Ki = 1.2, u_min", "q_ctl = pid(Kp = 0.2, Ki = 0.4, u_min")),
    mutant("hold_rate_gain", (HOLD, HOLD.replace("Kp = 0.4", "Kp = 0.5"))),
    mutant("hold_attitude_integral", (HOLD, HOLD.replace("Ki = 0.5", "Ki = 0.4"))),
    mutant("hold_attitude_stays_continuous", (HOLD, HOLD.replace("θ_ctl = pid(", "θ_ctl = PID(; "))),
    mutant("hold_attitude_slower", ('"q_ctl/u" => "to_elevator/u", "to_elevator/y" => "plant/δe"))\nend',
                                    '"q_ctl/u" => "to_elevator/u", "to_elevator/y" => "plant/δe"),\n'
                                    '          sample_times = discrete ? (θ_ctl = Relative(2),) : (;))\nend')),
    mutant("hold_elevator_not_negated", ("             to_elevator = Fn{Float64}(-));\n          input_wires = (\"θ_ref\"",
                                         "             to_elevator = Fn{Float64}(identity));\n          input_wires = (\"θ_ref\"")),
    mutant("cruise_rate_seed_sign", ("set(s = (u_int = -solution.δe,))", "set(s = (u_int = solution.δe,))")),
]
