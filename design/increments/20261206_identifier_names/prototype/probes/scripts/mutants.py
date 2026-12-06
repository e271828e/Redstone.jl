# Mutants of section 9: `python3 mutants.py apply NAME` / `restore NAME`, run from the worktree.
import sys, shutil, os, subprocess
M = {
 'child_names': ('src/assembly.jl', "    is_identifier(name) && return true\n    push!(diags, IllegalName(path = path, site = :child", "    true && return true\n    push!(diags, IllegalName(path = path, site = :child"),
 'faces': ('src/structure.jl', "        is_identifier(n) ||\n            push!(diags, IllegalName(path = path, site = :face", "        true ||\n            push!(diags, IllegalName(path = path, site = :face"),
 'contract_keys': ('src/assembly.jl', "            is_identifier(name) ||\n                push!(diags, IllegalName(path = path, site = :contract", "            true ||\n                push!(diags, IllegalName(path = path, site = :contract"),
 'store_keys': ('src/assembly.jl', "            if !is_identifier(name)\n                push!(diags, IllegalName(path = path, site = :store", "            if false\n                push!(diags, IllegalName(path = path, site = :store"),
 'port_fields': ('src/build.jl', "        misnamed = misnamed_position(P)\n", "        misnamed = site === :port ? nothing : misnamed_position(P)\n"),
 'root_input_fields': ('src/build.jl', "        misnamed = misnamed_position(P)\n", "        misnamed = site === :root_input ? nothing : misnamed_position(P)\n"),
 's_fields': ('src/assembly.jl', "            (store === :x_init || !isbits(value)) && continue", "            (store === :x_init || store === :s_init || !isbits(value)) && continue"),
 'm_fields': ('src/assembly.jl', "            (store === :x_init || !isbits(value)) && continue", "            (store === :x_init || store === :m_init || !isbits(value)) && continue"),
 'walker_first_level': ('src/leaves.jl', "        found = _misnamed_position(field_type, position)\n", "        found = nothing\n"),
 'walker_opens_opaque': ('src/leaves.jl', "function _misnamed_position(::Type{P}, prefix) where {P}\n    _atom(P) && return nothing", "function _misnamed_position(::Type{P}, prefix) where {P}\n    (P <: Real || P <: Enum || P === Symbol) && return nothing"),
 'predicate_loosened': ('src/leaves.jl', "is_identifier(name) = Base.isidentifier(name)", "is_identifier(name) = !any(c -> c in ('.', '[', '/'), String(name))"),
 'transparent_tuple': ('src/assembly.jl', "    container && getfield(comp, transparent_field) isa NamedTuple && return nothing", "    container && return nothing"),
 'sep_dot': ('src/assembly.jl', 'sep::AbstractString = "_",', 'sep::AbstractString = ".",'),
 'symbol_whole': ('src/readers.jl', "    parsed = parse_leaf(authored.leaf)\n    parsed isa LeafRefusal &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    head, steps = parsed\n    head === nothing || return parsed", "    authored.leaf isa Symbol && !isempty(String(authored.leaf)) && return (authored.leaf, AccessStep[])\n    parsed = parse_leaf(authored.leaf)\n    parsed isa LeafRefusal &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    head, steps = parsed\n    head === nothing || return parsed"),
}
cmd, name = sys.argv[1], sys.argv[2]
f, old, new = M[name]
bk = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_probes/backup_' + os.path.basename(f)
if cmd == 'apply':
    s = open(f).read()
    n = s.count(old)
    assert n >= 1, (name, n)
    shutil.copy(f, bk)
    open(f, 'w').write(s.replace(old, new))
    open('/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_probes/mutant_' + name + '.txt', 'w').write(f"file: {f}\n--- old\n{old}\n+++ new\n{new}\n")
elif cmd == 'restore':
    shutil.copy(bk, f)
    os.remove(bk)
