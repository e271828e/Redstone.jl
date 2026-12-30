# The stepper seam's mutants: which starts reuse the table, how often a start is evaluated, the
# frames of the evaluations, what an attempt finds, and the report of the partials read as zero.

OPENED = "_integrate_step!(model, hooks, land_at, continued && !wrote)"
RESTORED_ESTIMATE = ("    copyto!(executor.xbuf, first(start_point(stepper)))\n    clock.t = t\n")
RESTORED_REJECTION = ("        copyto!(executor.xbuf, first(start_point(model.stepper)))\n        clock.t = t\n")
ATTEMPT = "        accepted = attempt!(model.stepper, executor, h, attempt)\n"
REPORT = "    _report_partials!(model, open_substep!(stepper, executor))\n"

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
         edits=[("src/model.jl", ATTEMPT, "        attempt > 1 && (evaluate!(executor); cursor.index = 1)\n" + ATTEMPT)]),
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
         edits=[("src/model.jl", "    phase === :start && (cursor.attempt = 1)   # the backend's own are the first attempt's (§13.4)\n", "")]),
    dict(name="probe_numbered_first", tests=["stepper"],
         edits=[("src/model.jl", "_phase!(executor.cursor, :start, 1)", "_phase!(executor.cursor, :start)")]),
    dict(name="second_stage_numbered_first", tests=["stepper"],
         edits=[("src/model.jl", "_phase!(cursor, :integrate, 1)", "_phase!(cursor, :integrate)")]),
    dict(name="estimate_start_framed_as_a_stage", tests=["stepper"],
         edits=[("src/step.jl", "starts_run ? :start : :integrate", ":integrate")]),
    dict(name="retry_is_the_first_attempt", tests=["rosenbrock"],
         edits=[("src/model.jl", ATTEMPT, ATTEMPT.replace("h, attempt)", "h, 1)"))]),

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
         edits=[("src/model.jl", REPORT, "    ZEROED[] = open_substep!(stepper, executor)\n    nothing\n"),
                ("src/model.jl", ATTEMPT, ATTEMPT +
                 "        let after = clock.t\n            clock.t = t\n"
                 "            _report_partials!(model, ZEROED[])\n"
                 "            clock.t = after\n            ZEROED[] = nothing\n        end\n"),
                ("src/model.jl", "# --- the stepper seam, framework side (§10.2, D-452) ----------------------------\n",
                 "const ZEROED = Ref{Union{Nothing,Vector{Float64}}}(nothing)\n")]),
    dict(name="partials_not_reported", tests=["rosenbrock"],
         edits=[("src/model.jl", REPORT, "    open_substep!(stepper, executor)\n    nothing\n")]),
    dict(name="zeroed_kept_from_the_step_before", tests=["rosenbrock"],
         edits=[("src/rosenbrock.jl", "    fill!(zeroed, 0.0)\n", "")]),
    dict(name="last_partial_of_the_row_named", tests=["rosenbrock"],
         edits=[("src/rosenbrock.jl", "isfinite(zeroed[row]) && (zeroed[row] = value)", "zeroed[row] = value")]),

    # a start whose derivative is not finite
    dict(name="nonfinite_start_meets_the_old_jacobian", tests=["rosenbrock"],
         edits=[("src/rosenbrock.jl",
                 "        all(isfinite, ẋ₀) || return _reject_nonfinite!(stepper, x₀, ẋ₀, h, attempt)\n", "")]),
]
