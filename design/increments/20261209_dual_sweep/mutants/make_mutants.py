# Writes each mutant as a patch against the worktree's src/, applicable with
# `git apply` from the worktree root. Each mutant is a list of (file, old, new).
import os, subprocess, tempfile, shutil
WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep"
OUT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/dual_sweep_probes/mutants"
NOM = "T !== Float64"
M = {}
M["M01_retype_nested_tuple"] = [("src/leaves.jl",
 "    P.name.wrapper{(_retype_parameter(T, p) for p in P.parameters)...}",
 "    P.name.wrapper{(T !== Float64 && P <: Tuple && p isa Type && p <: Tuple ? p : _retype_parameter(T, p)\n                    for p in P.parameters)...}")]
M["M02_retype_opaque_tuple"] = [("src/leaves.jl",
 "    P isa DataType && !isempty(P.parameters) && !ismutabletype(P) || return P\n    P.name.wrapper",
 "    P isa DataType && !isempty(P.parameters) && !ismutabletype(P) || return P\n    T !== Float64 && P <: Tuple && !isbitstype(P) && return P\n    P.name.wrapper")]
M["M03_contract_namedtuple"] = [("src/leaves.jl",
 "retype_entry(::Type{T}, ::Type{P}) where {T,P} = retype(T, P)",
 "retype_entry(::Type{T}, ::Type{P}) where {T,P} = T !== Float64 && P <: NamedTuple ? P : retype(T, P)")]
M["M04_accepts_struct_embed"] = [("src/leaves.jl",
 "     length(P.parameters) == length(V.parameters)) || return false\n    all(declared isa Type",
 "     length(P.parameters) == length(V.parameters)) || return false\n    T !== Float64 && !at_wire && !(P <: Union{Tuple,NamedTuple,SArray}) && return false\n    all(declared isa Type")]
M["M05_requesters_nominal_only"] = [("src/build.jl",
 "        isempty(flag_ports) && continue\n        reason =",
 "        (isempty(flag_ports) || T !== Float64) && continue\n        reason =")]
M["M06_layout_offsets"] = [("src/build.jl",
 "            offsets[L] = get(offsets, L, 0) + count(==(L), leaves)",
 "            offsets[L] = get(offsets, L, 0) + (T !== Float64 && L !== T ? 1 : count(==(L), leaves))")]
M["M07_bare_marker"] = [("src/declare.jl",
 "    decl isa NamedTuple ? map(entry_at, decl) : entry_at(decl)",
 "    decl isa NamedTuple ? map(entry_at, decl) :\n        S !== Float64 && tier === CONTINUOUS && decl isa Type && decl <: NoFeedthrough ? retype(S, decl) : entry_at(decl)")]
M["M08_probe_value_at_cell"] = [("src/build.jl",
 "            synthesize_probe_value(declared)",
 "            synthesize_probe_value(T === Float64 ? declared : cell_type)")]
M["M09_probe_override_skipped"] = [("src/build.jl",
 "            synthesize_probe_value(declared)",
 "            T !== Float64 && which(probe_value, Tuple{Type{declared}}).module !== Redstone &&\n                throw(ProbeValueMiss(:no_method, declared, nothing))\n            synthesize_probe_value(declared)")]
M["M10_pinning_discrete"] = [("src/build.jl",
 "        for (face, input_type) in pairs(declared_at(u_types, entry.instance, entry.tier, T))",
 "        for (face, input_type) in pairs(declared_at(u_types, entry.instance, CONTINUOUS, T))")]
M["M11_activation_walk_order"] = [("src/build.jl",
 "    for ci in order\n        entry = structure.components[ci]",
 "    for ci in (T === Float64 ? order : eachindex(structure.components))\n        entry = structure.components[ci]")]
M["M12_bare_sarray_derivative"] = [("src/build.jl",
 "    # The declared shape picks the law: a bare state's derivative is one value.\n    is_bare(x) &&",
 "    # The declared shape picks the law: a bare state's derivative is one value.\n    T !== Float64 && x isa SArray && typeof(ẋ) !== typeof(x) &&\n        return Diagnostic[ConformanceFailure(path = path, what = \"x_deriv\", reason = :field_type,\n                                             shape = :x_init, field = default_name(x_init),\n                                             observed = typeof(ẋ), declared = typeof(x),\n                                             activation = T)]\n    is_bare(x) &&")]
M["M13_opaque_store_refused"] = [("src/leaves.jl",
 "    P === V && return true\n",
 "    T !== Float64 && !at_wire && _opaque(P) && return false\n    P === V && return true\n")]
M["M14_requester_slot_local"] = [("src/build.jl",
 "            requesters[addr[(entry.path, port_name)].offsets[1] + 1] =",
 "            requesters[T === Float64 ? addr[(entry.path, port_name)].offsets[1] + 1 :\n                       findfirst(==(port_name), flag_ports)] =")]
import sys
for name, edits in M.items():
    if len(sys.argv) > 1 and name not in sys.argv[1:]: continue
    tmp = tempfile.mkdtemp(dir="/private/tmp/claude-501/s/936237150399/scratchpad")
    files = sorted(set(f for f, _, _ in edits))
    for f in files:
        for side in ("a", "b"):
            os.makedirs(os.path.join(tmp, side, os.path.dirname(f)), exist_ok=True)
            shutil.copy(os.path.join(WT, f), os.path.join(tmp, side, f))
    for f, old, new in edits:
        p = os.path.join(tmp, "b", f)
        s = open(p).read()
        assert s.count(old) == 1, (name, old[:60], s.count(old))
        open(p, "w").write(s.replace(old, new))
    patch = ""
    for f in files:
        r = subprocess.run(["git", "diff", "--no-index", "a/" + f, "b/" + f], cwd=tmp, capture_output=True, text=True)
        patch += r.stdout
    open(os.path.join(OUT, name + ".patch"), "w").write(patch)
    shutil.rmtree(tmp)
    print(name, len(patch.splitlines()), "lines")
