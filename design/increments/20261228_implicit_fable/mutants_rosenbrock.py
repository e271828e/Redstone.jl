# The mutants of `Rodas5P`: the tableau, the attempt's order of acts, the control rule, the
# dense output, the time derivative, the linear algebra and the diagnostics.
R, S, D = "src/rosenbrock.jl", "src/stepper.jl", "src/deployment.jl"
T = ["rosenbrock"]

MUTANTS = [
    dict(name="end_weight", tests=T, edits=[(S, "b = (-7.502846399306121,", "b = (-7.502836399306121,")]),
    dict(name="dense_weight", tests=T, edits=[(S, "d = ((25.948786856663858,", "d = ((25.938786856663858,")]),
    dict(name="no_dense", tests=T, edits=[(R, "@generated function dense!(stepper::RosenbrockStepper{A}, x̂, ẋ₁, θ::Float64, h′) where {A}",
                                              "@generated function unused!(stepper::RosenbrockStepper{A}, x̂, ẋ₁, θ::Float64, h′) where {A}")]),
    dict(name="no_time_derivative", tests=T, edits=[(R, "    if δ > 0\n", "    if false\n")]),
    dict(name="time_past_the_end", tests=T, edits=[(R, "min(h, sqrt(h * eps(max(abs(t_start), h))))", "2h")]),
    dict(name="stale_jacobian", tests=T, edits=[(R, "_zero_nonfinite!(model, state_jacobian!(jacobian, model.executor))",
                                                    "cursor.attempt > 1 || _zero_nonfinite!(model, state_jacobian!(jacobian, model.executor))")]),
    dict(name="no_partial_check", tests=T, edits=[(R, "isfinite(matrix[index]) && continue", "continue")]),
    dict(name="partial_kept", tests=T, edits=[(R, "        matrix[index] = 0.0\n", "")]),
    dict(name="partial_unreported", tests=T, edits=[(R, "        _report_partial!(model, mod1(index, size(matrix, 1)), matrix[index])\n", "")]),
    dict(name="partial_reported_each_attempt", tests=T, edits=[(R, "    _opens_episode!(model.partial_steps, row, model.steps) || return nothing\n", "")]),
    dict(name="partial_episode_past_a_door", tests=T, edits=[("src/model.jl", "    fill!(model.partial_steps, NO_STEP)\n", "")]),
    dict(name="names_the_column", tests=T, edits=[(R, "mod1(index, size(matrix, 1))", "cld(index, size(matrix, 1))")]),
    dict(name="partials_of_a_nonfinite_start", tests=T, edits=[(R, "if !all(isfinite, ẋ₀)", "if false")]),
    dict(name="phase_not_put_back", tests=T, edits=[(R, "        cursor.phase, cursor.index = :integrate, 1\n", "")]),
    dict(name="attempt_cleared", tests=T, edits=[(R, "cursor.phase, cursor.index = :jacobian, 0", "_phase!(cursor, :jacobian)")]),
    dict(name="singular_taken", tests=T, edits=[(R, "if singular > 0", "if false")]),
    dict(name="no_swap", tests=T, edits=[(R, "size_i > largest && ((pivot, largest) = (i, size_i))", "nothing")]),
    dict(name="rhs_not_swapped", tests=T, edits=[(R, "rhs[j], rhs[pivots[j]] = rhs[pivots[j]], rhs[j]", "nothing")]),
    dict(name="no_strongest_shrink", tests=T, edits=[(S, "strongest_from = 2)", "strongest_from = typemax(Int))")]),
    dict(name="strongest_at_once", tests=T, edits=[(S, "strongest_from = 2)", "strongest_from = 1)")]),
    dict(name="gains_of_order_3", tests=T, edits=[(S, "pi_error = 0.7 / 5, pi_memory = 0.4 / 5", "pi_error = 0.7 / 3, pi_memory = 0.4 / 3")]),
    dict(name="no_warning", tests=T, edits=[(D, "algorithm isa Rodas5P ? _frozen_outputs(build, algorithm) : Diagnostic[]", "Diagnostic[]")]),
    dict(name="warns_of_a_source", tests=T, edits=[(D, "any(in((:x, :u)), bundle_names(stage, entry.declared, entry.tier, ())) || continue", "")]),
]
