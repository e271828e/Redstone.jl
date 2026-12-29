# The survivors of mutants_review.py, on more test files.
MUTANTS = [
    {'name': 'own_tag_at_float64', 'tests': ['adaptive', 'precompile', 'build'], 'edits': [('src/jacobian.jl', '_jacobian_scalar(::Type{Float64}) = ServiceDual\n', '')]},
    {'name': 'chunk_size_of_its_own', 'tests': ['adaptive'], 'edits': [('src/jacobian.jl', 'executor.chunk_size, executor.mstores', 'chunk_size = 1, executor.mstores')]},
    {'name': 'discrete_output_warned', 'tests': ['adaptive'], 'edits': [('src/deployment.jl', '        entry.tier === CONTINUOUS || continue\n        seeded', '        seeded')]},
    {'name': 'control_of_order_4', 'tests': ['adaptive'], 'edits': [('src/stepper.jl', '(order = 5, pi_error = 0.7 / 5', '(order = 4, pi_error = 0.7 / 5')]},
    {'name': 'freeze_of_the_whole_array', 'tests': ['library', 'library_controllers', 'build', 'linearize'], 'edits': [('src/library/junctions.jl', 'drop_partials.(u)', 'drop_partials(u)')]},
    {'name': 'nonfinite_owner_the_first', 'tests': ['adaptive', 'stepper'], 'edits': [('src/model.jl', 'cursor.comp, cursor.fn, cursor.index = _state_owner(model, flat_index), FN_NONE, 0', 'cursor.comp, cursor.fn, cursor.index = 1, FN_NONE, 0')]},
]
