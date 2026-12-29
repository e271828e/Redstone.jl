# The cold review's mutants: what the sets of the binding and of the method leave out.
R, S, D, J = "src/rosenbrock.jl", "src/stepper.jl", "src/deployment.jl", "src/jacobian.jl"

MUTANTS = [
    # the copy plan past one scalar leaf and one mode store
    dict(name="one_slot_a_cell", tests=["jacobian", "rosenbrock"], edits=[(J, "[(L, last_slot[L] += 1) for L in", "[(L, last_slot[L] + 1) for L in")]),
    dict(name="first_mode_alone", tests=["jacobian", "rosenbrock"], edits=[(J, "    @inbounds for i in eachindex(targets)\n        targets[i][] = sources[i][]", "    @inbounds for i in 1:1\n        targets[i][] = sources[i][]")]),
    # the tableau's other rows
    dict(name="coupling_weight", tests=["rosenbrock"], edits=[(S, "g = ((), (-14.155112264123755,)", "g = ((), (-14.156112264123755,)")]),
    dict(name="late_coupling_weight", tests=["rosenbrock"], edits=[(S, "-40.06618937091002", "-40.06718937091002")]),
    dict(name="time_weight", tests=["rosenbrock"], edits=[(S, "2.325825639765069, 0, 0, 0)", "2.326825639765069, 0, 0, 0)")]),
    dict(name="dense_last_row", tests=["rosenbrock"], edits=[(S, "72.92137995996029", "72.93137995996029")]),
    # the attempt
    dict(name="error_times_h", tests=["rosenbrock"], edits=[(R, "_scaled_error(stepper, 1.0)", "_scaled_error(stepper, _seconds(h))")]),
    dict(name="nonfinite_start_kept", tests=["rosenbrock"], edits=[(R, "            xnext .= x₀ .+ h .* ẋ₀\n", "            copyto!(xnext, x₀)\n")]),
    dict(name="nonfinite_start_shrinks_softly", tests=["rosenbrock"], edits=[(R, "xnext .= x₀ .+ h .* ẋ₀\n            return _decide!(stepper, _seconds(h), Inf, cursor.attempt)", "xnext .= x₀ .+ h .* ẋ₀\n            return _decide!(stepper, _seconds(h), 2.0, 1)")]),
    dict(name="attempt_ordinal_lost", tests=["rosenbrock"], edits=[(R, "_scaled_error(stepper, 1.0), cursor.attempt)", "_scaled_error(stepper, 1.0), 1)")]),
    dict(name="first_stage_in_the_jacobian", tests=["rosenbrock"], edits=[(R, "        evaluate!(model); copyto!(ẋ₀, ẋ)\n        if", "        cursor.phase = :jacobian\n        evaluate!(model); copyto!(ẋ₀, ẋ)\n        if")]),
    # the derivative in time
    dict(name="difference_not_realized", tests=["rosenbrock"], edits=[(R, "δ = t_start + min(h, sqrt(h * eps(max(abs(t_start), h)))) - t_start", "δ = min(h, sqrt(h * eps(max(abs(t_start), h))))")]),
    dict(name="stale_time_derivative", tests=["rosenbrock"], edits=[(R, "        fill!(ẋₜ, 0)\n", "        nothing\n")]),
    dict(name="clock_scale_lost", tests=["rosenbrock"], edits=[(R, "eps(max(abs(t_start), h))", "eps(h)")]),
    # the linear algebra
    dict(name="infinite_pivot_taken", tests=["rosenbrock"], edits=[(R, "isfinite(reciprocal) && isfinite(largest) || return j", "isfinite(reciprocal) || return j")]),
    dict(name="factors_not_swapped", tests=["rosenbrock"], edits=[(R, "for col in 1:n\n                system[j, col], ", "for col in j:n\n                system[j, col], ")]),
    # the warning of a declared zero
    dict(name="stage_one_unwarned", tests=["rosenbrock"], edits=[(D, "((y_state, ports.stage1), (y_feedthrough, ports.stage2))", "((y_feedthrough, ports.stage2),)")]),
    dict(name="state_reader_unwarned", tests=["rosenbrock"], edits=[(D, ":x in fields || :u in fields", ":u in fields")]),
    dict(name="flag_output_warned", tests=["rosenbrock"], edits=[(D, "any(L -> L <: AbstractFloat, cell_types(seeded[port]))", "any(L -> !(L <: ForwardDiff.Dual), cell_types(seeded[port]))")]),
    dict(name="pinned_inputs_warned", tests=["rosenbrock"], edits=[(D, ":u in fields && _partials_enter(entry.declared)", ":u in fields")]),
    dict(name="one_walking_input_unwarned", tests=["rosenbrock"], edits=[(D, "any(feedthrough_faces(declared)) do face", "all(feedthrough_faces(declared)) do face")]),
    dict(name="open_input_unwarned", tests=["rosenbrock"], edits=[(D, "!isconcretetype(seeded) || ", "")]),
    dict(name="pinned_open_input_warned", tests=["rosenbrock"], edits=[(D, "        _is_marker(declared.ins[face]) && return false\n", "")]),
    # what moved to the shared stepper
    dict(name="bs3_shrinks_fivefold", tests=["adaptive", "stepper", "lattices", "localization"], edits=[(S, "pi_memory = 0.4 / 3, strongest_from = typemax(Int))", "pi_memory = 0.4 / 3, strongest_from = 2)")]),
    dict(name="dp5_shrinks_fivefold", tests=["adaptive", "stepper", "lattices", "localization"], edits=[(S, "pi_memory = 0.04, strongest_from = typemax(Int))", "pi_memory = 0.04, strongest_from = 2)")]),
]
