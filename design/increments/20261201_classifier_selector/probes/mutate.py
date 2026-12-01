import sys
mutant, path = sys.argv[1], sys.argv[2]
s = open(path).read()
edits = {
    "m1_cap_128": [("selectors; init = 1.0) > 64", "selectors; init = 1.0) > 128")],
    "m2_inputs_only": [("for value in (values(u)..., m)", "for value in values(u)"),
                       ("    m = _assign_selectors!(m, remaining)\n", "")],
    "m3_top_level_only": [("selectors = Any[leaf for value in (values(u)..., m)\n                                for leaf in _leaf_values(value) if _is_selector(leaf)]",
                           "selectors = Any[value for value in (values(u)..., m) if _is_selector(value)]"),
                          ("_assign_selectors!(value, choice::Vector{Any}) = any(_is_selector, _leaf_values(value)) ?",
                           "_assign_selectors!(value, choice::Vector{Any}) = _is_selector(value) ? popfirst!(choice) : false ?")],
}[mutant]
for old, new in edits:
    assert s.count(old) == 1, (mutant, old)
    s = s.replace(old, new)
open(path, "w").write(s)
