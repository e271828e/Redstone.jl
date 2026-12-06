# The fixer's three mutants. Each is applied by string replacement, its test file
# run, and the file restored from the saved text (never `git checkout`, which
# would drop the fix). Usage: python3 mutants.py NAME [NAME...]
import sys, subprocess, os
WT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix'
OUT = '/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_fix_probes'

MUTANTS = {
 'r_headless_syntax_old_order': ('src/readers.jl',
   "    parsed = parse_leaf(authored.leaf)\n    parsed isa LeafRefusal &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    head, steps = parsed\n    head === nothing || return parsed",
   "    parsed = parse_leaf(authored.leaf)\n    leaf_text = String(authored.leaf)\n    parsed isa LeafRefusal && (isempty(leaf_text) || !(first(leaf_text) in ('.', '['))) &&\n        return (push!(diags, _leaf_violation(label, authored, mount, parsed)); nothing)\n    parsed isa LeafRefusal && (parsed = (nothing, AccessStep[]))\n    head, steps = parsed\n    head === nothing || return parsed",
   ['readers']),
 # restores the exemption the fix removed
 'transparent_field_exempt': ('src/assembly.jl',
   "            _named_child!(diags, path, name, name) || continue\n            for (key, element)",
   "            bare || _named_child!(diags, path, name, name) || continue\n            for (key, element)",
   ['assembly']),
 'r_store_key_no_continue': ('src/assembly.jl',
   "                                         declaration = store))\n                continue\n",
   "                                         declaration = store))\n",
   ['build']),
}

def run(name):
    f, old, new, files = MUTANTS[name]
    path = os.path.join(WT, f)
    saved = open(path).read()
    assert saved.count(old) == 1, f'{name}: count {saved.count(old)}'
    log = os.path.join(OUT, f'mutant_{name}.log')
    open(path, 'w').write(saved.replace(old, new))
    try:
        env = dict(os.environ, JULIA_LOAD_PATH='@')
        with open(log, 'w') as out:
            code = subprocess.call(['julia', '-t', 'auto', '--startup-file=no', '--check-bounds=yes',
                                    '--warn-overwrite=yes', '--depwarn=yes', '--project=test',
                                    'test/runtests.jl', *files], cwd=WT, stdout=out,
                                   stderr=subprocess.STDOUT, env=env)
    finally:
        open(path, 'w').write(saved)
    lines = open(log).read().splitlines()
    fails = [l.strip() for l in lines if 'Test Failed at' in l or 'Error During Test at' in l]
    with open(os.path.join(OUT, 'mutants_summary.log'), 'a') as out:
        out.write(f'== {name} ({" ".join(files)}) exit {code} {"RED" if code != 0 else "SURVIVED"}\n')
        for l in fails[:6]:
            out.write('  ' + l[:200] + '\n')

for name in sys.argv[1:]:
    run(name)
