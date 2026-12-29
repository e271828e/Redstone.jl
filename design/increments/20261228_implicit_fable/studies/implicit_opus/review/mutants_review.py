# The reviewer's set. Run by design/tools/mutants/run.py.
I = "src/implicit.jl"; S = "src/stepper.jl"; PINS = ["implicit"]
MUTANTS = [
    dict(name="leaves_of_a_port_all_from_its_first", tests=PINS, edits=[(I, "(_cell_key(L), taken[k] += 1)", "(_cell_key(L), taken[k] + 1)")]),
    dict(name="leaf_offset_of_the_first_block", tests=PINS, edits=[(I, "k = findfirst(==(L), eltypes)::Int", "k = 1")]),
    dict(name="copies_land_at_the_source_offset", tests=PINS, edits=[(I, "push!(group.from, from); push!(group.to, to)", "push!(group.from, from); push!(group.to, from)")]),
    dict(name="copies_once_at_binding", tests=PINS, edits=[(I, "    foreach(_copy_leaves!, held)\n", "    isnan(by_time[1]) && foreach(_copy_leaves!, held)\n"),
        (I, "                 zeros(T, n_x), NaN)", "                 fill(T(NaN), n_x), NaN)")]),
    dict(name="time_not_seeded", tests=PINS, edits=[(I, "_seed_slot(D, clock.t, n_x + 1 - before)", "_seed_slot(D, clock.t, 0)")]),
    dict(name="tag_of_the_services_nested", tests=PINS, edits=[(I, "ForwardDiff.Dual{JacobianTag,T,SERVICE_WIDTH}", "ForwardDiff.Dual{ServiceTag,T,SERVICE_WIDTH}")]),
    dict(name="finite_test_of_the_first_state_alone", tests=PINS, edits=[(I, "@inbounds for i in axes(U, 1)", "@inbounds for i in 1:1")]),
    dict(name="finite_test_of_the_last_state_alone", tests=PINS, edits=[(I, "finite &= isfinite(U[i, s])", "finite = isfinite(U[i, s])")]),
    dict(name="error_of_the_last_state_alone", tests=PINS, edits=[(I, "scaled_error = max(scaled_error, _over_scale", "scaled_error = max(0.0, _over_scale")]),
    dict(name="pivot_compared_with_partials", tests=PINS, edits=[(I, "abs(_seconds(W[i, k])) > abs(_seconds(W[pivot, k]))", "abs(W[i, k]) > abs(W[pivot, k])")]),
    dict(name="chunk_size_of_the_default", tests=PINS + ["executor"], edits=[(I, "executor.chunk_size, executor.mstores", "executor.mstores")]),
    dict(name="error_gain_of_dp5", tests=PINS, edits=[(I, "pi_error = 0.7 / 5", "pi_error = 0.17")]),
    dict(name="state_not_put_back_in_a_nonfinite_end", tests=PINS, edits=[(I, "            return _decide!(stepper, _seconds(h), Inf)", "            return _decide!(stepper, _seconds(h), 2.0)")]),
    dict(name="notice_keeps_the_memory", tests=PINS + ["adaptive"], edits=[(I, "(control.memory = 0.0; jacobian.t = NaN; nothing)", "(jacobian.t = NaN; nothing)")]),
    dict(name="time_term_without_the_length", tests=PINS, edits=[(I, "time_weight = RODAS5P_TIME[s] * h", "time_weight = RODAS5P_TIME[s] * _seconds(h)")]),
    dict(name="estimate_start_of_the_floor", tests=PINS + ["adaptive"], edits=[(I, "    _estimate_start!(stepper, model, reach, h_limit)", "    (stepper.control.proposal = h_limit; copyto!(stepper.x₀, model.executor.xbuf); nothing)")]),
    dict(name="stage_ordinal_one_past", tests=PINS, edits=[(I, "_phase!(cursor, :integrate, index)", "_phase!(cursor, :integrate, index + 1)")]),
    dict(name="dense_end_dropped", tests=PINS, edits=[(I, "x̂[i] = (1 - θ) * x₀[i] + θ * (xnext[i] + (1 - θ) * bend)", "x̂[i] = (1 - θ) * x₀[i] + θ * (xnext[i] + (1 - θ) * bend * θ)")]),
]
