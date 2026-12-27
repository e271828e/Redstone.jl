# The clock's limit: the cold review's faults, none of them in the prototyper's set.

MODEL, FRAME, SIM, TABLE = "src/model.jl", "src/frame.jl", "src/sim.jl", "src/table.jl"
STRUCTURE, DIAGNOSTICS = "src/structure.jl", "src/diagnostics.jl"

FIXED_TIE = "t < t_end || _refuse_boundary(model, :resolution,\n"

MUTANTS = [
    # --- the limit ------------------------------------------------------------
    dict(name="limit_steps_rounded_down", tests=["lattices", "lifecycle"],
         edits=[(MODEL, "steps = cld(lattice.frame * denominator(lattice.bound), numerator(lattice.bound))\n    largest",
                        "steps = max(1, fld(lattice.frame * denominator(lattice.bound), numerator(lattice.bound)))\n    largest")]),
    dict(name="limit_period_in_ticks", tests=["lattices"],
         edits=[(MODEL, "init = 0) * lattice.base\n", "init = 0)\n")]),
    dict(name="limit_rounded_up", tests=["lattices"],
         edits=[(MODEL, "Int(clamp(fld(div(", "Int(clamp(cld(div(")]),
    dict(name="limit_short_by_one", tests=["lattices"],
         edits=[(MODEL, "0, typemax(Int) - largest_period))", "0, typemax(Int) - largest_period - 1))")]),
    dict(name="door_wants_two_frames", tests=["lattices", "lifecycle"],
         edits=[(MODEL, "    deployment.lattice.frame ≤ clock.last_position", "    2 * widen(deployment.lattice.frame) ≤ clock.last_position")]),
    # --- the ties -------------------------------------------------------------
    dict(name="fixed_tie_passes_without_state", tests=["lattices"],
         edits=[(FRAME, FIXED_TIE, "isempty(exec.xbuf) || " + FIXED_TIE)]),
    dict(name="fixed_tie_passes_after_t_star", tests=["lattices", "localization"],
         edits=[(FRAME, FIXED_TIE, "localizations > 0 || " + FIXED_TIE)]),
    dict(name="proposed_tie_passes_after_t_star", tests=["lattices", "adaptive"],
         edits=[(FRAME, "t < t_end || _refuse_boundary(model, :resolution, _exact_sum(t, h))",
                        "localizations > 0 || t < t_end || _refuse_boundary(model, :resolution, _exact_sum(t, h))")]),
    dict(name="proposed_span_ends_by_length", tests=["lattices", "adaptive", "stepper"],
         edits=[(FRAME, "ends_span = t_end == t_to", "ends_span = h == t_to - t")]),
    dict(name="fixed_tie_after_step", tests=["lattices"],
         edits=[(FRAME, """                t < t_end || _refuse_boundary(model, :resolution,
                    _exact_instant(clock, origin + position, i, units, steps))
                h = integrate_step!(model, t_end - t, t_to, k)
""", """                h = integrate_step!(model, t_end - t, t_to, k)
                t < t_end || _refuse_boundary(model, :resolution,
                    _exact_instant(clock, origin + position, i, units, steps))
""")]),
    dict(name="localized_end_leaves_span_open", tests=["lattices", "localization", "events"],
         edits=[(FRAME, "(i += 1; spanned = ends_span) : (localizations += 1)",
                        "(i += 1; spanned = ends_span) : (localizations += 1; i += 1; spanned = ends_span)")]),
    # --- the bounds -----------------------------------------------------------
    dict(name="conversion_takes_2_63", tests=["lifecycle"],
         edits=[(MODEL, "count < 2.0^63 ? round_to", "count ≤ 2.0^63 ? round_to")]),
    dict(name="duration_may_run_no_frame", tests=["lifecycle"],
         edits=[(SIM, "frame_count = max(1, _frames_to(", "frame_count = identity(_frames_to(")]),
    dict(name="t_to_before_origin_taken", tests=["lifecycle"],
         edits=[(SIM, "isfinite(t_to) && t_to ≥ _origin_clock(sim.model.exec.clock.t₀) ||", "isfinite(t_to) ||")]),
    dict(name="zero_t_plus_taken", tests=["lifecycle"],
         edits=[(SIM, "isfinite(t_plus) && t_plus > 0 ||", "isfinite(t_plus) && t_plus ≥ 0 ||")]),
    dict(name="duration_saturates_at_first_frame", tests=["lifecycle"],
         edits=[(SIM, "min(frame_count, typemax(Int) - frame)", "min(frame_count, typemax(Int) - frame - 6)")]),
    # --- the trial binding ----------------------------------------------------
    dict(name="trial_skips_scopes", tests=["discrete"],
         edits=[(STRUCTURE, "    foreach(scope -> check_counts(scope.timing, scope.rates), structure.scopes)\n", "")]),
    dict(name="trial_skips_components", tests=["discrete"],
         edits=[(STRUCTURE, "entry.tier === DISCRETE && check_counts(entry.timing, entry.rates)", "nothing")]),
    # --- the kind -------------------------------------------------------------
    dict(name="message_gap_signed", tests=["diagnostics"],
         edits=[(DIAGNOSTICS, "Float64(abs(d.instant - Rational{BigInt}(d.t)))", "Float64(d.instant - Rational{BigInt}(d.t))")]),
    dict(name="refusal_carries_no_clock", tests=["lattices"],
         edits=[(FRAME, "t = _seconds(model.exec.clock.t), instant = instant", "t = Float64(instant), instant = instant")]),
]
