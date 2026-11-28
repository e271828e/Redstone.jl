# Mutant table and applier. `python3 -I mutants.py apply <tree> <id>` applies one
# mutant, asserting each old string occurs exactly once; `list` prints the ids.
import sys, pathlib

M = {}
def m(id, path, *pairs, subset):
    M[id] = (path, pairs, subset)

DEP = "src/deployment.jl"
SUB_DEP = "discrete show descriptor diagnostics build trace stepper lattices adaptive"

# Section 11's named mutants.
m("m01_row_float_product", DEP,
  ("Δt = _nearest(Int128(D) * numerator(Δt_r), Int128(denominator(Δt_r)))",
   "Δt = D * Float64(Δt_r)"), subset=SUB_DEP)
m("m02_row_float_of_exact", DEP,
  ("Δt = _nearest(Int128(D) * numerator(Δt_r), Int128(denominator(Δt_r)))",
   "Δt = Float64(D * Δt_r)"), subset=SUB_DEP)
m("m03_frame_default_unanchored", DEP,
  ("""    elseif !isempty(unanchored)
        push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = :unanchored,
                                       paths = unanchored, grid = grid))
        nothing
    else""",
   """    elseif !isempty(unanchored)
        Δt_frame_r
    else"""), subset=SUB_DEP)
m("m04_grid_dropped", DEP,
  ("paths = unanchored, grid = grid))", "paths = unanchored))"), subset=SUB_DEP)
m("m05_frame_default_anchored", DEP,
  ("        grid.admissible                                   # the coarsest admissible value",
   "        grid.admissible === nothing ? nothing : Δt_frame_r"), subset=SUB_DEP)
m("m06_info_line_restored", DEP,
  ("    # One throw per call (§9.1, D-229).\n    isempty(diags) || throw(DiagnosticError(diags))\n",
   "    # One throw per call (§9.1, D-229).\n    isempty(diags) || throw(DiagnosticError(diags))\n"
   "    Δt_base === nothing && bound.Δt_base !== nothing && @info \"Δt_base derived as $(bound.Δt_base) s (§9.2)\"\n"),
  subset=SUB_DEP)
m("m07_advisory_restored", DEP,
  ("               bound.lattice, Diagnostic[])",
   "               bound.lattice, (Δt_base === nothing && bound.Δt_base !== nothing && !isempty(bound.schedule.rows) && minimum(r.D for r in bound.schedule.rows) > 1) ? Diagnostic[EmptyFaceSelection(path = \"x\", key = :x)] : Diagnostic[])"),
  subset=SUB_DEP)
m("m08_neither_takes_frame", DEP,
  ("        grid.admissible                                   # the coarsest admissible value",
   "        something(grid.admissible, Δt_frame_r)"), subset=SUB_DEP)
m("m09_anchor_loop_skipped_for_given", DEP,
  ("    for anchor in anchors\n        D, Φ = _anchor_counts(anchor, Δt_r)",
   "    for anchor in (Δt_base === nothing ? anchors : typeof(anchors)())\n        D, Φ = _anchor_counts(anchor, Δt_r)"),
  subset=SUB_DEP)
m("m10_given_dropped_without_discrete", DEP,
  ("    Δt_r = if Δt_base !== nothing\n",
   "    Δt_r = if Δt_base !== nothing && !any(entry.tier === DISCRETE for entry in structure.components)\n        nothing\n    elseif Δt_base !== nothing\n"),
  subset=SUB_DEP)
m("m11_absent_branch_reads_frame", DEP,
  ("    elseif !isempty(unanchored)\n",
   "    elseif Δt_frame_r === nothing\n        nothing\n    elseif !isempty(unanchored)\n"), subset=SUB_DEP)
m("m12_derive_arm_restored", DEP,
  ("    Δt_r = if Δt_base !== nothing\n",
   "    Δt_r = if Δt_base === :derive\n        grid.admissible\n    elseif Δt_base !== nothing\n"), subset=SUB_DEP)
m("m13_show_base_always", "src/show.jl",
  ('    (deployment.Δt_base === nothing ? "" : "Δt_base = $(repr(deployment.Δt_base)), ") *',
   '    "Δt_base = $(repr(deployment.Δt_base)), " *'), subset="show descriptor stepper adaptive")
m("m14_show_repr_nothing_on_A0", "src/show.jl",
  ('Δt_base === nothing ? "Δt_base" : repr(Δt_base)', 'repr(Δt_base)'), subset="show descriptor")
m("m15_descriptor_dt_base_always", "src/descriptor.jl",
  ("    deployment.Δt_base === nothing || (body = merge(body, (dt_base = _rational(deployment.Δt_base),)))",
   "    body = merge(body, (dt_base = deployment.Δt_base === nothing ? nothing : _rational(deployment.Δt_base),))"),
  subset="descriptor")
m("m16_schema_requires_dt_base", "src/descriptor.json",
  ('"required": ["build", "dt_frame", "h_max",', '"required": ["build", "dt_frame", "dt_base", "h_max",'),
  subset="descriptor")
# Further mutants of this review.
m("m17_dash_label", "src/show.jl",
  ('_seconds_label(::Int, ::Nothing) = "—"', '_seconds_label(::Int, ::Nothing) = "0//1"'), subset="show descriptor")
m("m18_unit_reads_given_base_without_rows", DEP,
  ("    unit = isempty(rows) ? wide(Δt_frame) : gcd(wide(Δt_frame), wide(Δt_base))",
   "    unit = Δt_base === nothing ? wide(Δt_frame) : gcd(wide(Δt_frame), wide(Δt_base))"), subset=SUB_DEP)
m("m19_unanchored_counts_continuous", DEP,
  ("if entry.tier === DISCRETE && entry.timing.anchor == 0]", "if entry.timing.anchor == 0]"), subset=SUB_DEP)
m("m20_row_float_of_wide_rational", DEP,
  ("Δt = _nearest(Int128(D) * numerator(Δt_r), Int128(denominator(Δt_r)))",
   "Δt = Float64(Rational{Int128}(D) * Δt_r)"), subset=SUB_DEP)
m("m21_dt_base_after_h_max", "src/descriptor.jl",
  ("    deployment.Δt_base === nothing || (body = merge(body, (dt_base = _rational(deployment.Δt_base),)))\n    body = merge(body, (h_max = _rational(deployment.h_max),))",
   "    body = merge(body, (h_max = _rational(deployment.h_max),))\n    deployment.Δt_base === nothing || (body = merge(body, (dt_base = _rational(deployment.Δt_base),)))"),
  subset="descriptor")
m("m22_unanchored_paths_empty", DEP,
  ("paths = unanchored, grid = grid))", "paths = String[], grid = grid))"), subset=SUB_DEP)
m("m24_unanchored_message_old", "src/diagnostics.jl",
  ("anchor the scope that holds \" *", "anchor the scope holding \" *"), subset="diagnostics")
m("m25_lattice_message_unchanged_for_derived", DEP,
  ("        push!(diags, DeploymentInvalid(parameter = :Δt_base, reason = :range,\n                                       value = Δt_r, related = Δt_frame_r))",
   "        push!(diags, DeploymentInvalid(parameter = :Δt_frame, reason = :range,\n                                       value = Δt_r, related = Δt_frame_r))"),
  subset=SUB_DEP)
m("m26_neither_hash_drops_base", DEP,
  ("hash(deployment.h_max, hash(deployment.Δt_base,\n                    hash(deployment.Δt_frame, seed))",
   "hash(deployment.h_max, hash(0,\n                    hash(deployment.Δt_frame, seed))"), subset=SUB_DEP)

for k in ("m18_unit_reads_given_base_without_rows", "m20_row_float_of_wide_rational"):
    p_, pairs_, _ = M[k]; M[k + "_full"] = (p_, pairs_, "")

for k, s in (("m18_unit_reads_given_base_without_rows", "discrete"), ("m20_row_float_of_wide_rational", "discrete"),
             ("m14_show_repr_nothing_on_A0", "show"), ("m17_dash_label", "show")):
    p_, pairs_, _ = M[k]; M[k + "_delta"] = (p_, pairs_, s)

if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "list":
        for k, (p, _, s) in M.items(): print(k, p, "|", s)
    elif cmd == "apply":
        tree, id = sys.argv[2], sys.argv[3]
        path, pairs, subset = M[id]
        f = pathlib.Path(tree) / path
        text = f.read_text()
        for old, new in pairs:
            n = text.count(old)
            if n != 1:
                sys.exit(f"{id}: old string occurs {n} times")
            text = text.replace(old, new)
        f.write_text(text)
        print(path)
    elif cmd == "subset":
        print(M[sys.argv[2]][2])
