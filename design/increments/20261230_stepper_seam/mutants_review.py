# The cold reviews' mutants of the stepper seam: what the stepper keeps between a start and its
# attempts, what the start leaves out, how the partials read as zero are told, what is read across
# a call of the seam, and what `Rodas5P` does as a substep opens.

SWEPT_OR_NOT = "        _evaluate_start!(model, fresh, starts_run ? :start : :integrate)\n"
ATTEMPT = "        accepted = attempt!(model.stepper, model, h, n_attempts)\n"
RK_KEPT = "    copyto!(x₀, model.executor.xbuf); copyto!(k₁, model.executor.ẋbuf)\n    nothing\n"
BY_STATE = "    _zero_nonfinite!(model, jacobian.by_state)\n"
BY_TIME = "    _zero_nonfinite!(model, jacobian.by_time)\n"
ESTIMATED = ("    start!(stepper, model, reach, Float64(deployment.h_max_start))\n"
             "    copyto!(executor.xbuf, first(start_point(stepper)))\n")
REJECTED = "        copyto!(executor.xbuf, first(start_point(model.stepper)))\n"
JACOBIAN_PHASE = "    cursor.phase, cursor.index = :jacobian, 0\n"

MUTANTS = [
    # what the stepper keeps
    dict(name="probe_replaces_the_kept_derivative", tests=["adaptive"],
         edits=[("src/stepper.jl", "    control.proposal = min(h, h_limit)\n",
                 "    control.proposal = min(h, h_limit)\n    copyto!(k₁, ẋ)\n")]),
    dict(name="rejection_spoils_the_kept_derivative", tests=["adaptive"],
         edits=[("src/model.jl", "        copyto!(executor.xbuf, first(start_point(model.stepper)))\n",
                 "        copyto!(executor.xbuf, first(start_point(model.stepper)))\n"
                 "        copyto!(last(start_point(model.stepper)), executor.ẋbuf)\n")]),
    dict(name="explicit_start_loses_its_partials", tests=["stepper", "adaptive", "continuous", "discrete", "localization", "linearize"],
         edits=[("src/stepper.jl", RK_KEPT,
                 "    copyto!(x₀, model.executor.xbuf); map!(drop_partials, k₁, model.executor.ẋbuf)\n    nothing\n")]),
    dict(name="implicit_start_loses_its_partials", tests=["rosenbrock"],
         edits=[("src/rosenbrock.jl", "copyto!(ẋ₀, model.executor.ẋbuf)", "map!(drop_partials, ẋ₀, model.executor.ẋbuf)")]),
    dict(name="t_star_keeps_the_start_before_it", tests=["stepper"],
         edits=[("src/step.jl", SWEPT_OR_NOT, "        localizations == 0 && _evaluate_start!(model, fresh, starts_run ? :start : :integrate)\n")]),
    dict(name="retry_takes_its_own_jacobian", tests=["rosenbrock"],
         edits=[("src/rosenbrock.jl", "        _factorize!(_system!(system, by_state, inv(h * $γ)), pivots)\n",
                 "        n_attempts > 1 && (flow_jacobian!(jacobian, model.executor); model.executor.cursor.index = 1)\n"
                 "        _factorize!(_system!(system, by_state, inv(h * $γ)), pivots)\n")]),

    # the calls of the seam
    dict(name="empty_state_enters_the_seam", tests=["stepper", "rosenbrock"],
         edits=[("src/model.jl",
                 "    isempty(executor.xbuf) && return nothing     # D-156\n    _phase!(cursor, phase)\n", "    _phase!(cursor, phase)\n")]),
    dict(name="attempts_counted_from_zero", tests=["rosenbrock"],
         edits=[("src/model.jl", ATTEMPT, ATTEMPT.replace("h, n_attempts)", "h, n_attempts - 1)"))]),

    # the partials read as zero
    dict(name="time_named_before_the_states", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", BY_STATE + BY_TIME, BY_TIME + BY_STATE)]),
    dict(name="time_partials_unreported", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", BY_TIME, "    map!(_finite_part, jacobian.by_time, jacobian.by_time)\n")]),
    dict(name="column_named_for_the_row", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", "mod1(index, size(partials, 1))", "cld(index, size(partials, 2))")]),
    dict(name="one_row_reported", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", "_opens_episode!(model.partial_steps, row, model.steps)",
                 "_opens_episode!(model.partial_steps, 1, model.steps)")]),
    dict(name="partials_of_the_estimate_unreported", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", "    # not `_phase!`, which would clear the attempt\n",
                 "    estimated = cursor.phase === :start\n"),
                ("src/jacobian.jl", BY_STATE + BY_TIME,
                 "    estimated || return (_zero_nonfinite!(model, jacobian.by_state); _zero_nonfinite!(model, jacobian.by_time))\n"
                 "    map!(_finite_part, jacobian.by_state, jacobian.by_state)\n"
                 "    map!(_finite_part, jacobian.by_time, jacobian.by_time)\n    nothing\n")]),

    # what is read across a call of the seam
    dict(name="start_read_across_the_estimate", tests=["stepper"],
         edits=[("src/model.jl", ESTIMATED,
                 "    x_start = first(start_point(stepper))\n"
                 "    start!(stepper, model, reach, Float64(deployment.h_max_start))\n"
                 "    copyto!(executor.xbuf, x_start)\n")]),
    dict(name="start_read_across_the_attempt", tests=["stepper"],
         edits=[("src/model.jl", ATTEMPT, "        x_start = first(start_point(model.stepper))\n" + ATTEMPT),
                ("src/model.jl", REJECTED, "        copyto!(executor.xbuf, x_start)\n")]),

    # what `Rodas5P` does as a substep opens
    dict(name="nonfinite_start_takes_a_jacobian", tests=["rosenbrock"],
         edits=[("src/rosenbrock.jl", "    all(isfinite, ẋ₀) && evaluate_jacobian!", "    evaluate_jacobian!")]),
    dict(name="jacobian_in_the_start_s_phase", tests=["stepper", "rosenbrock"],
         edits=[("src/jacobian.jl", JACOBIAN_PHASE, "    cursor.index = 0\n")]),
    dict(name="jacobian_passes_counted_on", tests=["stepper", "rosenbrock"],
         edits=[("src/jacobian.jl", JACOBIAN_PHASE, "    cursor.phase = :jacobian\n")]),
    dict(name="jacobian_clears_the_attempt", tests=["stepper", "rosenbrock"],
         edits=[("src/jacobian.jl", JACOBIAN_PHASE, "    _phase!(cursor, :jacobian)\n")]),

    # an empty state
    dict(name="empty_state_estimated", tests=["adaptive", "stepper"],
         edits=[("src/model.jl", "    isempty(executor.xbuf) && return nothing     # D-156\n    (; clock) = executor\n",
                 "    (; clock) = executor\n")]),
]
