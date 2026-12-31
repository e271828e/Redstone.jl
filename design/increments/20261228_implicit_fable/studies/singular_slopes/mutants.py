# The mutants of the warning's advice, which depends on ForwardDiff's `nansafe_mode` (D-605).

D = "src/diagnostics.jl"

MUTANTS = [
    dict(name="advice_the_other_way", tests=["diagnostics"],
         edits=[(D, '(nansafe ? "" :\n', '(!nansafe ? "" :\n')]),
    dict(name="probe_the_other_way", tests=["diagnostics"],
         edits=[(D, "const _KEEPS_FINITE_PARTIALS = !isnan(", "const _KEEPS_FINITE_PARTIALS = isnan(")]),
    dict(name="advice_left_out", tests=["diagnostics"],
         edits=[(D, "$(_partial_cures(_KEEPS_FINITE_PARTIALS)); the next", "the next")]),
]
