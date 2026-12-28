# Mutants for the pins of `DP5` and of the constants both adaptive methods read by their type.
STEPPER = "src/stepper.jl"
DEPLOYMENT = "src/deployment.jl"
ADAPTIVE = ["adaptive"]
MUTANTS = [
    # The tableau: the literal attempt.
    dict(name="node_of_the_fifth_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "c = (0, 1 / 5, 3 / 10, 4 / 5, 8 / 9, 1, 1)", "c = (0, 1 / 5, 3 / 10, 4 / 5, 4 / 5, 1, 1)")]),
    dict(name="weight_of_the_sixth_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "46732 / 5247, 49 / 176, -5103 / 18656", "46732 / 5247, 49 / 176, -5103 / 18655")]),
    dict(name="weight_of_the_end", tests=ADAPTIVE,
         edits=[(STEPPER, "-2187 / 6784, 11 / 84)", "-2187 / 6784, 11 / 85)", 2)]),
    dict(name="weight_of_the_estimate", tests=ADAPTIVE,
         edits=[(STEPPER, "22 / 525, -1 / 40)", "22 / 525, 1 / 40)")]),
    # The controller's constants, read by the method's type.
    dict(name="order_of_dp5", tests=ADAPTIVE,
         edits=[(STEPPER, "(order = 5, pi_error", "(order = 4, pi_error")]),
    dict(name="order_of_bs3", tests=ADAPTIVE,
         edits=[(STEPPER, "(order = 3, pi_error", "(order = 2, pi_error")]),
    dict(name="error_gain_of_dp5", tests=ADAPTIVE,
         edits=[(STEPPER, "pi_error = 0.17,", "pi_error = 0.7 / 5,")]),
    dict(name="memory_gain_of_dp5", tests=ADAPTIVE,
         edits=[(STEPPER, "pi_memory = 0.04)", "pi_memory = 0.4 / 5)")]),
    dict(name="rejection_shrinks_by_the_cube_root", tests=ADAPTIVE,
         edits=[(STEPPER, "max(STEP_STRONGEST, STEP_SAFETY * scaled_error^(-1 / order))",
                          "max(STEP_STRONGEST, STEP_SAFETY / cbrt(scaled_error))")]),
    dict(name="no_history_grows_by_the_cube_root", tests=ADAPTIVE,
         edits=[(STEPPER, "control.memory == 0.0 ? STEP_SAFETY * scaled_error^(-1 / order)",
                          "control.memory == 0.0 ? STEP_SAFETY / cbrt(scaled_error)")]),
    dict(name="starting_bound_by_the_cube_root", tests=ADAPTIVE,
         edits=[(STEPPER, "reltol^(1 / _control_constants(A).order)", "cbrt(reltol)")]),
    # The dense output.
    dict(name="plain_cubic_hermite", tests=ADAPTIVE,
         edits=[(STEPPER, "        w_k = (θ * (1 - θ))^2 * h′\n", "        w_k = 0.0 * h′\n")]),
    dict(name="quartic_term_reversed", tests=ADAPTIVE,
         edits=[(STEPPER, "            x̂[i] += w_k * $", "            x̂[i] -= w_k * $")]),
    dict(name="dense_weight_of_the_third_stage", tests=ADAPTIVE,
         edits=[(STEPPER, "87487479700 / 32700410799", "87487479700 / 32700410790 * 1.01")]),
    dict(name="dense_output_boxes_its_weights", tests=ADAPTIVE,
         edits=[(STEPPER, "        w_k = (θ * (1 - θ))^2 * h′\n",
                          "        w_k = Ref{Any}((θ * (1 - θ))^2 * h′)[]\n")]),
    # A `Dual`'s steps and the carried state, for either method.
    dict(name="checkpoint_drops_the_memory", tests=ADAPTIVE,
         edits=[(STEPPER, "control === nothing || ((control.proposal, control.memory) = carried)",
                          "control === nothing || (control.proposal = first(carried); control.memory = 0.0)")]),
    dict(name="estimate_reads_the_partials", tests=ADAPTIVE,
         edits=[(STEPPER, "            x₁ = _seconds(xnext[i])\n",
                          "            x₁ = _seconds(xnext[i]) + (xnext[i] isa ForwardDiff.Dual ? abs(sum(ForwardDiff.partials(xnext[i]))) : 0.0)\n")]),
    # The record around the method: a watched run that localizes on the generic Hermite.
    dict(name="watched_dense_output_not_forwarded", tests=ADAPTIVE,
         edits=[("test/test_adaptive.jl", "dense!(stepper::WatchedStepper, x̂, ẋ₁, θ::Float64, h′) = dense!(stepper.inner, x̂, ẋ₁, θ, h′)\n", "")]),
    # The token.
    dict(name="refusal_names_the_other_token", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, "_check_tolerances(:DP5, reltol, abstol)", "_check_tolerances(:BS3, reltol, abstol)")]),
    dict(name="message_names_the_other_token", tests=["diagnostics"],
         edits=[(DEPLOYMENT, "a tolerance of `$method` — got", "a tolerance of `BS3` — got")]),
    dict(name="dp5_takes_any_tolerance", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, "        _check_tolerances(:DP5, reltol, abstol)\n", "")]),
    dict(name="dp5_swaps_its_tolerances_in_print", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, '"(reltol = ", repr(algorithm.reltol)', '"(reltol = ", repr(algorithm.abstol)')]),
    # The image: a loop over four types infers `keywords` as no type.
    dict(name="workload_loops_over_four_types", tests=["precompile"],
         edits=[("src/precompile.jl", "    foreach(((algorithm = BS3(),)", "    for keywords in ((algorithm = BS3(),)"),
                ("src/precompile.jl", "(algorithm = Heun(),))) do keywords\n", "(algorithm = Heun(),))\n")]),
]
