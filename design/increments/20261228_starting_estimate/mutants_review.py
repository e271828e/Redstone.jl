# The cold review's mutants of the first step's estimate, those that mutants_first_step.py lacks.
STEPPER = "src/stepper.jl"
MODEL = "src/model.jl"
DEPLOYMENT = "src/deployment.jl"
ADAPTIVE = ["adaptive"]
MUTANTS = [
    # The scales, where the tolerances of the tests make two expressions one.
    dict(name="least_scale_is_reltol", tests=ADAPTIVE,
         edits=[(STEPPER, "speed / max(size, abstol / reltol)", "speed / max(size, reltol)")]),
    dict(name="scale_at_the_probes_state", tests=ADAPTIVE,
         edits=[(STEPPER, "change / (abstol + reltol * abs(_seconds(x₀[i])))", "change / (abstol + reltol * abs(_seconds(x[i])))")]),
    dict(name="change_scaled_without_abstol", tests=ADAPTIVE,
         edits=[(STEPPER, "change / (abstol + reltol * abs(_seconds(x₀[i])))", "change / (reltol * abs(_seconds(x₀[i])))")]),
    dict(name="signed_change", tests=ADAPTIVE,
         edits=[(STEPPER, "change = abs(_seconds(ẋ[i]) - _seconds(k₁[i])) / probe", "change = (_seconds(ẋ[i]) - _seconds(k₁[i])) / probe")]),
    dict(name="signed_speed", tests=ADAPTIVE,
         edits=[(STEPPER, "size, speed = abs(_seconds(x₀[i])), abs(_seconds(k₁[i]))", "size, speed = abs(_seconds(x₀[i])), _seconds(k₁[i])")]),
    dict(name="signed_size", tests=ADAPTIVE,
         edits=[(STEPPER, "size, speed = abs(_seconds(x₀[i])), abs(_seconds(k₁[i]))", "size, speed = _seconds(x₀[i]), abs(_seconds(k₁[i]))")]),
    # The probe's reach.
    dict(name="probe_of_four_ulps", tests=ADAPTIVE,
         edits=[(MODEL, "ulp = eps(_seconds(t))", "ulp = 4 * eps(_seconds(t))")]),
    dict(name="probe_ends_at_the_instants_own_length", tests=ADAPTIVE,
         edits=[(MODEL, "(reach = land_at - _seconds(t))", "(reach = land_at)")]),
    # The floor's cap on the count, which lengthens a first step, and never past its bound. The second and
    # the third leave the shaping rule's own test standing, so that the first step's pin is the one to fail.
    dict(name="no_cap_at_the_floors_count", tests=ADAPTIVE,
         edits=[(MODEL, "min(ceil((r - slack) / cap), floor_steps))", "ceil((r - slack) / cap))")]),
    dict(name="no_cap_at_the_floors_count_in_the_first_step", tests=ADAPTIVE,
         edits=[(MODEL, "min(ceil((r - slack) / cap), floor_steps))",
                 "min(ceil((r - slack) / cap), model.steps == 1 ? Inf : floor_steps))")]),
    dict(name="cap_of_one_for_two_in_the_first_step", tests=ADAPTIVE,
         edits=[(MODEL, "min(ceil((r - slack) / cap), floor_steps))",
                 "min(ceil((r - slack) / cap), floor_steps - (model.steps == 1 && floor_steps == 2)))")]),
    # When the estimate runs.
    dict(name="started_by_the_step_count", tests=ADAPTIVE,
         edits=[("src/step.jl", "propose(model.stepper) == Inf && _start_stepper!", "model.steps == 1 && _start_stepper!")]),
    dict(name="estimate_before_the_drain", tests=ADAPTIVE,
         edits=[("src/step.jl", "        wrote = step_start!(hooks)\n",
                 "        something(propose(model.stepper), 0.0) == Inf &&\n"
                 "            _start_stepper!(model, oftype(model.exec.clock.t, position.t_due), land_at)\n"
                 "        wrote = step_start!(hooks)\n")]),
    dict(name="estimate_leaves_a_memory", tests=ADAPTIVE,
         edits=[(STEPPER, "    control.proposal = min(h, h_limit)\n", "    control.proposal = min(h, h_limit)\n    control.memory = 1.0\n")]),
    # The deployment.
    dict(name="inexact_text_of_a_grid", tests=["diagnostics", "adaptive"],
         edits=[(DEPLOYMENT, "(name in (:h_max, :h_min, :h_max_start) ?", "(name in (:h_max, :h_min) ?")]),
    dict(name="refused_under_an_adaptive_method_alone", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, "    if h_max_start !== nothing && h_max_start_r !== nothing\n", "    if proposing && h_max_start !== nothing && h_max_start_r !== nothing\n")]),
    dict(name="given_bound_dropped_under_fixed_steps", tests=ADAPTIVE,
         edits=[(DEPLOYMENT, "h_min = h_min_r, h_max_start = h_max_start_r,", "h_min = h_min_r, h_max_start = proposing ? h_max_start_r : nothing,")]),
]
