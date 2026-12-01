import sys
mutant, root = sys.argv[1], sys.argv[2]
T, D = root + "/src/tracer.jl", root + "/src/diagnostics.jl"
edits = {
    "r1_cap_131072": [(T, "bool_enum_leaves; init = 1.0) > 65_536", "bool_enum_leaves; init = 1.0) > 131_072")],
    "r1_cap_32768": [(T, "bool_enum_leaves; init = 1.0) > 65_536", "bool_enum_leaves; init = 1.0) > 32_768")],
    "r2_inputs_only": [(T, "for value in (values(u)..., m)", "for value in values(u)"),
                       (T, "    m = _substitute_leaves!(m, remaining)\n", "")],
    "r3_top_level_only": [(T, "bool_enum_leaves = Any[leaf for value in (values(u)..., m)\n                           for leaf in _leaf_values(value) if _is_bool_or_enum(leaf)]",
                           "bool_enum_leaves = Any[value for value in (values(u)..., m) if _is_bool_or_enum(value)]"),
                          (T, "_substitute_leaves!(value, choice::Vector{Any}) = any(_is_bool_or_enum, _leaf_values(value)) ?",
                           "_substitute_leaves!(value, choice::Vector{Any}) = _is_bool_or_enum(value) ? popfirst!(choice) : false ?")],
    "r4_no_member_catch": [(T, "                err isa InternalInvariant && rethrow()\n                :structural, trues(length(faces), length(ports))",
                            "                rethrow()")],
    "r5_skip_throwing_combination": [(T, "            err isa Undecidable || rethrow()\n            trace_mode = :sampled",
                                      "            err isa Undecidable || continue\n            trace_mode = :sampled")],
    "w1_no_global_clause": [(D, '''" (on the branches taken at the build's probe; if a branch on " *
                              "a number, the state or the time routes it, the loop is real)")''', '"")')],
    "w2_clause_on_real_chord": [(D, '''sentence *= "; $(_hop(hop)), a wire the loop does not need"''',
                                 '''sentence *= "; $(_hop(hop)) (on the branches taken at the build's probe), a wire the loop does not need"''')],
    "w3_exactly_back": [(D, '" traced from their code")', '" checked exactly from their code")')],
    "w4_sampled_takes_global_clause": [(D, '''" (on the sampled paths; an untaken branch may still route it)" :''',
                                        '''" (on the sampled paths; an untaken branch may still route it) (on the branches taken at the build's probe)" :''')],
}[mutant]
for path, old, new in edits:
    s = open(path).read()
    assert s.count(old) == 1, (mutant, old)
    open(path, "w").write(s.replace(old, new))
