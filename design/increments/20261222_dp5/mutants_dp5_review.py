# The cold review's mutants for `DP5`: the entries of the tableau, the shared code and the token
# that `mutants_dp5.py` leaves out.
STEPPER = "src/stepper.jl"
DEPLOYMENT = "src/deployment.jl"
ADAPTIVE = ["adaptive"]
MUTANTS = [
    # The tableau's other entries.
    dict(name="node_of_the_second_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "c = (0, 1 / 5, 3 / 10, 4 / 5,", "c = (0, 3 / 10, 3 / 10, 4 / 5,")]),
    dict(name="node_of_the_last_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "8 / 9, 1, 1),", "8 / 9, 1, 8 / 9),")]),
    dict(name="weight_of_the_third_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "(3 / 40, 9 / 40)", "(3 / 40, 9 / 41)")]),
    dict(name="weight_of_the_fourth_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "-56 / 15, 32 / 9", "-56 / 15, 32 / 9.01")]),
    dict(name="weight_of_the_fifth_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "-212 / 729", "-211 / 729")]),
    dict(name="last_stage_beside_the_end", tests=ADAPTIVE,
         edits=[(STEPPER, "-2187 / 6784, 11 / 84)),\n", "-2187 / 6784, 11 / 85)),\n")]),
    dict(name="estimate_without_the_last_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "22 / 525, -1 / 40)", "22 / 525, 0)")]),
    dict(name="estimate_weight_of_the_fifth_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "-17253 / 339200", "-17253 / 339210")]),
    dict(name="dense_output_without_the_last_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "69997945 / 29380423", "0")]),
    dict(name="dense_weight_of_the_fifth_stage_off_by_a_thousandth", tests=ADAPTIVE,
         edits=[(STEPPER, "701980252875 / 199316789632", "701980252875 / 199516789632")]),
    dict(name="dense_weight_of_the_sixth_stage_off_by_a_hundredth", tests=ADAPTIVE,
         edits=[(STEPPER, "-1453857185 / 822651844", "-1453857185 / 830651844")]),
    # What `BS3` keeps.
    dict(name="error_gain_of_bs3", tests=ADAPTIVE,
         edits=[(STEPPER, "pi_error = 0.7 / 3", "pi_error = 0.17")]),
    dict(name="memory_gain_of_bs3", tests=ADAPTIVE,
         edits=[(STEPPER, "pi_memory = 0.4 / 3", "pi_memory = 0.04")]),
    dict(name="starting_bound_by_the_fifth_root", tests=ADAPTIVE,
         edits=[(STEPPER, "reltol^(1 / _control_constants(A).order)", "reltol^(1 / 5)")]),
    dict(name="roots_are_the_fifth_for_both", tests=ADAPTIVE,
         edits=[(STEPPER, "scaled_error^(-1 / order)", "scaled_error^(-1 / 5)", 2)]),
    # The carried state.
    dict(name="checkpoint_omits_the_memory", tests=ADAPTIVE,
         edits=[(STEPPER, "control === nothing ? nothing : (control.proposal, control.memory)",
                          "control === nothing ? nothing : (control.proposal, 0.0)")]),
    dict(name="checkpoint_omits_the_proposal", tests=ADAPTIVE,
         edits=[(STEPPER, "control === nothing ? nothing : (control.proposal, control.memory)",
                          "control === nothing ? nothing : (0.9 * control.proposal, control.memory)")]),
    dict(name="memory_enters_by_the_wrong_sign", tests=ADAPTIVE,
         edits=[(STEPPER, "control.memory^pi_memory", "control.memory^-pi_memory")]),
    # The token.
    dict(name="dp5_proposes_nothing", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, "proposes(::DP5) = true", "proposes(::DP5) = false")]),
    dict(name="dp5_swaps_its_tolerances", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, "        _check_tolerances(:DP5, reltol, abstol)\n        new(Float64(reltol), Float64(abstol))",
                             "        _check_tolerances(:DP5, reltol, abstol)\n        new(Float64(abstol), Float64(reltol))")]),
    dict(name="dp5_has_a_tighter_default", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, "DP5(; reltol::Real = 1e-3,", "DP5(; reltol::Real = 1e-4,")]),
    dict(name="one_bad_tolerance_reported_of_two", tests=["adaptive", "diagnostics"],
         edits=[(DEPLOYMENT, "\"§10.2, D-461\"))\n    end\n    refuse_any(diags)\n",
                             "\"§10.2, D-461\"))\n    end\n    refuse_any(diags[1:min(1, end)])\n")]),
    # The workload.
    dict(name="workload_without_dp5", tests=["precompile"],
         edits=[("src/precompile.jl", "(algorithm = DP5(),),\n", "\n")]),
]
