import sys, pathlib
name, tree = sys.argv[1], pathlib.Path(sys.argv[2])
dep = tree / "src/deployment.jl"; diag = tree / "src/diagnostics.jl"
def sub(path, old, new):
    s = path.read_text(encoding="utf-8")
    assert s.count(old) == 1, (name, old, s.count(old))
    path.write_text(s.replace(old, new), encoding="utf-8")
if name == "m1_always_base":
    sub(dep, "push!(diags, Δt_base === nothing ?\n", "push!(diags, false ?\n")
elif name == "m2_always_frame":
    sub(dep, "push!(diags, Δt_base === nothing ?\n", "push!(diags, true ?\n")
elif name == "m3_swapped":
    sub(dep, "value = Δt_frame_r, related = Δt_r) :", "value = Δt_r, related = Δt_frame_r) :")
elif name == "m4_no_arm":
    sub(diag, "d.reason === :range && d.related !== nothing && d.parameter === :Δt_frame &&",
              "false && d.reason === :range && d.related !== nothing && d.parameter === :Δt_frame &&")
else:
    raise SystemExit("unknown mutant")
