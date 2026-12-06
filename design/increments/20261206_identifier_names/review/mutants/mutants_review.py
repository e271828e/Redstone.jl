# Cold review mutants: the builder's fourteen re-run, then the reviewer's own.
# Usage (from the worktree): python3 mutants_review.py NAME [NAME...] | all | builder | own
import sys, subprocess, os
WT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review'
OUTDIR = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_review_probes/mutants'
BUILD = ['assembly', 'build', 'diagnostics']
READ = ['readers']

builder = {
 'child_names': ('src/assembly.jl', "    is_identifier(name) && return true\n    push!(diags, IllegalName(path = path, site = :child", "    true && return true\n    push!(diags, IllegalName(path = path, site = :child", BUILD),
 'faces': ('src/structure.jl', "        is_identifier(n) ||\n            push!(diags, IllegalName(path = path, site = :face", "        true ||\n            push!(diags, IllegalName(path = path, site = :face", BUILD),
 'contract_keys': ('src/assembly.jl', "            is_identifier(name) ||\n                push!(diags, IllegalName(path = path, site = :contract", "            true ||\n                push!(diags, IllegalName(path = path, site = :contract", BUILD),
 'store_keys': ('src/assembly.jl', "            if !is_identifier(name)\n                push!(diags, IllegalName(path = path, site = :store", "            if false\n                push!(diags, IllegalName(path = path, site = :store", BUILD),
 'port_fields': ('src/build.jl', "        misnamed = misnamed_position(P)\n", "        misnamed = site === :port ? nothing : misnamed_position(P)\n", BUILD),
 'root_input_fields': ('src/build.jl', "        misnamed = misnamed_position(P)\n", "        misnamed = site === :root_input ? nothing : misnamed_position(P)\n", BUILD),
 's_fields': ('src/assembly.jl', "            (store === :x_init || !isbits(value)) && continue", "            (store === :x_init || store === :s_init || !isbits(value)) && continue", BUILD),
 'm_fields': ('src/assembly.jl', "            (store === :x_init || !isbits(value)) && continue", "            (store === :x_init || store === :m_init || !isbits(value)) && continue", BUILD),
 'walker_first_level': ('src/leaves.jl', "        found = _misnamed_position(field_type, position)\n", "        found = nothing\n", BUILD),
 'walker_opens_opaque': ('src/leaves.jl', "function _misnamed_position(::Type{P}, prefix) where {P}\n    _atom(P) && return nothing", "function _misnamed_position(::Type{P}, prefix) where {P}\n    (P <: Real || P <: Enum || P === Symbol) && return nothing", BUILD),
 'predicate_loosened': ('src/leaves.jl', "is_identifier(name) = Base.isidentifier(name)", "is_identifier(name) = !any(c -> c in ('.', '[', '/'), String(name))", BUILD),
 'transparent_tuple': ('src/assembly.jl', "    container && getfield(comp, transparent_field) isa NamedTuple && return nothing", "    container && return nothing", BUILD),
 'sep_dot': ('src/assembly.jl', 'sep::AbstractString = "_",', 'sep::AbstractString = ".",', BUILD),
 'symbol_whole': ('src/readers.jl', "    parsed = parse_leaf(authored.leaf)\n    parsed isa LeafRefusal &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    head, steps = parsed\n    head === nothing || return parsed", "    authored.leaf isa Symbol && !isempty(String(authored.leaf)) && return (authored.leaf, AccessStep[])\n    parsed = parse_leaf(authored.leaf)\n    parsed isa LeafRefusal &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    head, steps = parsed\n    head === nothing || return parsed", READ),
}

own = {
 # each `_named_child!` call site alone
 'r_child_component_field': ('src/assembly.jl', "            _named_child!(diags, path, name, name) || continue\n            push!(kids", "            push!(kids", BUILD),
 'r_child_container_field': ('src/assembly.jl', "            bare || _named_child!(diags, path, name, name) || continue", "            bare || true || continue", BUILD),
 'r_child_key': ('src/assembly.jl', "                key isa Symbol && !_named_child!(diags, path, name, key) && continue\n", "", BUILD),
 # a refused child name still gives a child
 'r_refused_child_kept': ('src/assembly.jl', "    push!(diags, IllegalName(path = path, site = :child, name = String(name), declaration = field))\n    false", "    push!(diags, IllegalName(path = path, site = :child, name = String(name), declaration = field))\n    true", BUILD),
 # the transparent container's own field name checked too
 'r_transparent_field_checked': ('src/assembly.jl', "            bare || _named_child!(diags, path, name, name) || continue", "            _named_child!(diags, path, name, name) || continue", BUILD),
 # a tuple index checked as a name
 'r_index_checked': ('src/assembly.jl', "                key isa Symbol && !_named_child!(diags, path, name, key) && continue", "                !_named_child!(diags, path, name, Symbol(key)) && continue", BUILD),
 # candidates list tuple containers again
 'r_candidates_tuples': ('src/assembly.jl', "        value isa NamedTuple && _is_container(value) && push!(container_fields, name)", "        _is_container(value) && push!(container_fields, name)", BUILD),
 # the reason always :no_container
 'r_reason_no_container': ('src/assembly.jl', "reason = container ? :tuple : :no_container", "reason = :no_container", BUILD),
 # an empty tuple declared transparent accepted
 'r_empty_tuple_ok': ('src/assembly.jl', "    container && getfield(comp, transparent_field) isa NamedTuple && return nothing", "    container && (getfield(comp, transparent_field) isa NamedTuple || isempty(getfield(comp, transparent_field))) && return nothing", BUILD),
 # the walker checks index steps as names (SArray and tuple)
 'r_walker_index_named': ('src/leaves.jl', "    by_name = !(P <: SArray || P <: Tuple)", "    by_name = true", BUILD),
 # the walker checks a tuple's index steps as names
 'r_walker_tuple_named': ('src/leaves.jl', "    by_name = !(P <: SArray || P <: Tuple)", "    by_name = !(P <: SArray)", BUILD + READ),
 # place!'s declaration for a port spelled :port
 'r_place_declaration': ('src/build.jl', "declaration = site === :port ? :y_types : site, entry = name,", "declaration = site, entry = name,", BUILD),
 # misnamed checked before the unstorable test: two refusals become one of the other kind
 'r_place_order': ('src/build.jl', "        refused_site = unstorable_position(P)\n", "        misnamed_first = misnamed_position(P)\n        if misnamed_first !== nothing\n            push!(diags, IllegalName(path = path, site = :field, name = last(misnamed_first), declaration = site === :port ? :y_types : site, entry = name, position = first(misnamed_first), declared = P))\n            return false\n        end\n        refused_site = unstorable_position(P)\n", BUILD),
 # the face check labels every face :input_wires
 'r_face_side': ('src/structure.jl', "    for (declaration, declared_names) in ((:input_wires, input_names), (:output_wires, output_names)),", "    for (declaration, declared_names) in ((:input_wires, input_names), (:input_wires, output_names)),", BUILD),
 # a contract key's declaration always :u_types
 'r_contract_declaration': ('src/assembly.jl', "                                         declaration = nameof(fn)))", "                                         declaration = :u_types))", BUILD),
 # a misnamed store key's value still walked (no continue)
 'r_store_key_no_continue': ('src/assembly.jl', "                                         declaration = store))\n                continue\n", "                                         declaration = store))\n", BUILD),
 # check_store_names call dropped from the walk
 'r_store_check_dropped': ('src/structure.jl', "                check_store_names(path, comp, diags)\n", "", BUILD),
 # headless face address with a syntax error read as headless (the old order)
 'r_headless_syntax_old_order': ('src/readers.jl', "    parsed = parse_leaf(authored.leaf)\n    parsed isa LeafRefusal &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    head, steps = parsed\n    head === nothing || return parsed",
   "    parsed = parse_leaf(authored.leaf)\n    leaf_text = String(authored.leaf)\n    parsed isa LeafRefusal && (isempty(leaf_text) || !(first(leaf_text) in ('.', '['))) &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    parsed isa LeafRefusal && (parsed = (nothing, AccessStep[]))\n    head, steps = parsed\n    head === nothing || return parsed", READ),
 # the headless default face drops its steps
 'r_headless_drops_steps': ('src/readers.jl', "    head === nothing || return (head, steps)\n    push!(diags, _reader_violation(label, authored, mount, :port_shape;", "    head === nothing || return (head, AccessStep[])\n    push!(diags, _reader_violation(label, authored, mount, :port_shape;", READ),
 # an input face asked of get_output_face read as unknown
 'r_output_input_face': ('src/readers.jl', "        push!(diags, face in inputs ?", "        push!(diags, false ?", READ),
 # the unknown input face reported with no field
 'r_input_unknown_field': ('src/readers.jl', "                                               field = face, candidates = faces)); nothing)", "                                               field = nothing, candidates = faces)); nothing)", READ),
 # the unknown output face reported with no candidates
 'r_output_unknown_candidates': ('src/readers.jl', "                                       field = face, candidates = faces))\n        return nothing", "                                       field = face))\n        return nothing", READ),
 # the parse failure on a face selector carries the head as field (old shape)
 'r_parse_failure_field': ('src/readers.jl', "    parsed isa LeafRefusal &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    head, steps = parsed\n    head === nothing || return parsed",
   "    parsed isa LeafRefusal &&\n        return (push!(diags, _reader_violation(label, authored, mount, parsed.reason; step = parsed.step, declared = parsed.declared, candidates = parsed.candidates, field = Symbol(authored.leaf))); nothing)\n    head, steps = parsed\n    head === nothing || return parsed", READ),
 # the empty-name message arm dropped
 'r_empty_message': ('src/diagnostics.jl', "    isempty(d.name) &&\n        return head *", "    false &&\n        return head *", BUILD),
}

WIDE_B = ['declare', 'assembly', 'build', 'diagnostics', 'leaves', 'show', 'descriptor', 'library', 'readers']
WIDE_R = ['readers', 'conditions', 'trim', 'linearize', 'bindings', 'devices', 'dataplane', 'roster']
own['w_transparent_field_checked'] = own['r_transparent_field_checked'][:3] + (WIDE_B,)
own['w_store_key_no_continue'] = own['r_store_key_no_continue'][:3] + (WIDE_B,)
own['w_headless_syntax_old_order'] = own['r_headless_syntax_old_order'][:3] + (WIDE_R,)
own['v_transparent_exempt'] = ('src/assembly.jl', "            _named_child!(diags, path, name, name) || continue\n            for (key", "            bare || _named_child!(diags, path, name, name) || continue\n            for (key", BUILD)
own['v_headless_syntax_old_order'] = own['r_headless_syntax_old_order']
own['v_store_key_no_continue'] = own['r_store_key_no_continue']
ALL = {**builder, **own}

def run(name):
    f, old, new, files = ALL[name]
    path = os.path.join(WT, f)
    s = open(path).read()
    n = s.count(old)
    log = os.path.join(OUTDIR, f'mutant_{name}.log')
    summary = os.path.join(OUTDIR, 'summary.log')
    if n < 1 or (name in own and n != 1):
        open(summary, 'a').write(f'== {name}: APPLY FAILED (count {n})\n'); return
    open(os.path.join(OUTDIR, f'mutant_{name}.patch.txt'), 'w').write(f'file: {f}\nfiles run: {" ".join(files)}\n--- old\n{old}\n+++ new\n{new}\n')
    open(path, 'w').write(s.replace(old, new))
    try:
        env = dict(os.environ, JULIA_LOAD_PATH='@')
        with open(log, 'w') as out:
            code = subprocess.call(['julia', '-t', 'auto', '--startup-file=no', '--check-bounds=yes', '--project=test', 'test/runtests.jl', *files], cwd=WT, stdout=out, stderr=subprocess.STDOUT, env=env)
    finally:
        subprocess.call(['git', 'checkout', '--', f], cwd=WT)
    status = subprocess.run(['git', 'status', '--short'], cwd=WT, capture_output=True, text=True).stdout.strip()
    text = open(log).read().splitlines()
    fails = [l for l in text if 'Test Failed at' in l or 'Error During Test at' in l][:4]
    totals = [l for l in text if l.startswith('  ') and '|' in l and any(l.strip().startswith(x) for x in files)]
    with open(summary, 'a') as out:
        out.write(f'== {name} (files: {" ".join(files)}) exit {code} {"RED" if code != 0 else "SURVIVED"}\n')
        for l in fails: out.write('  ' + l.strip()[:220] + '\n')
        for l in totals: out.write('  ' + ' '.join(l.split()) + '\n')
        if status: out.write(f'  TREE NOT CLEAN: {status}\n')

args = sys.argv[1:]
names = list(ALL) if args == ['all'] else list(builder) if args == ['builder'] else list(own) if args == ['own'] else args
for name in names:
    run(name)
open(os.path.join(OUTDIR, 'summary.log'), 'a').write('DONE ' + ' '.join(args) + '\n')
