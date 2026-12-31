# The stepper seam's mutants: which starts reuse the table, how often a start is evaluated, the
# frames of the evaluations, what an attempt finds, and the report of the partials read as zero.

OPENED = "_integrate_step!(model, hooks, land_at, continued && !wrote)"
RESTORED_ESTIMATE = ("    copyto!(executor.xbuf, first(start_point(stepper)))\n    clock.t = t\n")
RESTORED_REJECTION = ("        copyto!(executor.xbuf, first(start_point(model.stepper)))\n        clock.t = t\n")
ATTEMPT = "        accepted = attempt!(model.stepper, model, h, n_attempts)\n"
BY_STATE = "    _zero_nonfinite!(model, jacobian.by_state)\n"
BY_TIME = "    _zero_nonfinite!(model, jacobian.by_time)\n"
REPORT = "        isfinite(value) || _report_partial!(model, mod1(index, size(partials, 1)), value)\n"

MUTANTS = [
    # which starts reuse the table
    dict(name="start_always_swept", tests=["stepper", "lattices"],
         edits=[("src/step.jl", OPENED, "_integrate_step!(model, hooks, land_at, false)"),
                ("src/step.jl", "        fresh = true\n", "")]),
    dict(name="first_start_always_swept", tests=["stepper", "lattices"],
         edits=[("src/step.jl", OPENED, "_integrate_step!(model, hooks, land_at, false)")]),
    dict(name="drain_that_wrote_reuses", tests=["stepper", "lattices"],
         edits=[("src/step.jl", OPENED, "_integrate_step!(model, hooks, land_at, continued)")]),
    dict(name="opened_call_reuses", tests=["stepper", "lattices"],
         edits=[("src/step.jl", OPENED, "_integrate_step!(model, hooks, land_at, !wrote)")]),
    dict(name="t_star_swept", tests=["stepper"],
         edits=[("src/step.jl", "        fresh = true\n", "        fresh = false\n")]),
    dict(name="t_star_keeps_the_step_start", tests=["stepper"],
         edits=[("src/step.jl", "        fresh = true\n", "")]),

    # how often a start is evaluated
    dict(name="retry_evaluates_the_start", tests=["adaptive"],
         edits=[("src/model.jl", ATTEMPT, "        n_attempts > 1 && (evaluate!(executor); cursor.index = 1)\n" + ATTEMPT)]),
    dict(name="first_attempt_evaluates_after_the_estimate", tests=["adaptive"],
         edits=[("src/step.jl", "            starts_run && _start_stepper!(model, t_limit, land_at)\n",
                 "            starts_run && (_start_stepper!(model, t_limit, land_at); evaluate!(executor))\n")]),

    # the frames
    dict(name="reused_start_unnumbered", tests=["stepper"],
         edits=[("src/model.jl", "(cursor.index = 1; executor.bodies.rhs())", "executor.bodies.rhs()")]),
    dict(name="estimate_start_in_the_first_attempt", tests=["stepper"],
         edits=[("src/model.jl", "    phase === :integrate && (cursor.attempt = 1)\n", "    cursor.attempt = 1\n")]),
    dict(name="start_in_no_attempt", tests=["stepper"],
         edits=[("src/model.jl", "    phase === :integrate && (cursor.attempt = 1)\n", "")]),
    dict(name="first_jacobian_in_no_attempt", tests=["stepper"],
         edits=[("src/model.jl", "    phase === :start && (cursor.attempt = 1)\n", "")]),
    dict(name="probe_numbered_first", tests=["stepper"],
         edits=[("src/model.jl", "_phase!(executor.cursor, :start, 1)", "_phase!(executor.cursor, :start)")]),
    dict(name="second_stage_numbered_first", tests=["stepper"],
         edits=[("src/model.jl", "_phase!(cursor, :integrate, 1)", "_phase!(cursor, :integrate)")]),
    dict(name="estimate_start_framed_as_a_stage", tests=["stepper"],
         edits=[("src/step.jl", "starts_run ? :start : :integrate", ":integrate")]),
    dict(name="retry_is_the_first_attempt", tests=["rosenbrock"],
         edits=[("src/model.jl", ATTEMPT, ATTEMPT.replace("h, n_attempts)", "h, 1)"))]),

    # what an attempt finds
    dict(name="estimate_leaves_the_state", tests=["adaptive"],
         edits=[("src/model.jl", RESTORED_ESTIMATE, "    clock.t = t\n")]),
    dict(name="estimate_leaves_the_clock", tests=["adaptive"],
         edits=[("src/model.jl", RESTORED_ESTIMATE, "    copyto!(executor.xbuf, first(start_point(stepper)))\n")]),
    dict(name="rejection_leaves_the_state", tests=["adaptive"],
         edits=[("src/model.jl", RESTORED_REJECTION, "        clock.t = t\n")]),
    dict(name="rejection_leaves_the_clock", tests=["adaptive"],
         edits=[("src/model.jl", RESTORED_REJECTION, "        copyto!(executor.xbuf, first(start_point(model.stepper)))\n")]),

    # the partials read as zero
    dict(name="partials_reported_after_the_attempt", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", BY_STATE + BY_TIME,
                 "    all(isfinite, jacobian.by_state) && all(isfinite, jacobian.by_time) ||\n"
                 "        (PARTIALS[] = (copy(jacobian.by_state), copy(jacobian.by_time)))\n"
                 "    map!(_finite_part, jacobian.by_state, jacobian.by_state)\n"
                 "    map!(_finite_part, jacobian.by_time, jacobian.by_time)\n"),
                ("src/model.jl", ATTEMPT, ATTEMPT +
                 "        if PARTIALS[] !== nothing\n            after = clock.t\n            clock.t = t\n"
                 "            foreach(partials -> _zero_nonfinite!(model, partials), PARTIALS[])\n"
                 "            clock.t = after\n            PARTIALS[] = nothing\n        end\n"),
                ("src/model.jl", "# --- the stepper seam, framework side (§10.2, D-452) ----------------------------\n",
                 "const PARTIALS = Ref{Any}(nothing)\n")]),
    dict(name="partials_not_reported", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", REPORT, "")]),
    dict(name="last_partial_of_the_row_named", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", "for index in eachindex(partials)", "for index in reverse(eachindex(partials))")]),
    dict(name="partials_reported_by_rows", tests=["rosenbrock"],
         edits=[("src/jacobian.jl", "for index in eachindex(partials)",
                 "for index in (LinearIndices(partials)[row, column] for row in axes(partials, 1) for column in axes(partials, 2))")]),

    # a start whose derivative is not finite
    dict(name="nonfinite_start_meets_the_old_jacobian", tests=["rosenbrock"],
         edits=[("src/rosenbrock.jl",
                 "        all(isfinite, ẋ₀) || return _reject_nonfinite!(stepper, x₀, ẋ₀, h, n_attempts)\n", "")]),
]
