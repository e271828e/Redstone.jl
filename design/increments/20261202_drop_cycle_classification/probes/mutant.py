# usage: python3 mutant.py apply|revert NAME  (worktree src edits; backup in probes/mutant_backup)
import sys, os, shutil
W='/Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification/'
B='/Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification_probes/mutant_backup/'
M={
 'field': ('src/diagnostics.jl', '    wires::Vector{Pair{String,String}}\nend\npath(d::AlgebraicCycle)',
           '    wires::Vector{Pair{String,String}}\n    classification::Union{Nothing,Symbol} = nothing\nend\npath(d::AlgebraicCycle)'),
 'discrete_edges': ('src/build.jl', '        has_stage(y_direct, entry.instance) || continue\n        for face in keys(keyed_ins(decls[ci]))',
           '        (has_stage(y_direct, entry.instance) && entry.tier !== DISCRETE) || continue\n        for face in keys(keyed_ins(decls[ci]))'),
 'selfloop': ('src/build.jl', '        length(scc) > 1 || first(scc) in successors[first(scc)] || continue',
           '        length(scc) > 1 || continue'),
 'trivial_scc': ('src/build.jl', '        length(scc) > 1 || first(scc) in successors[first(scc)] || continue',
           ''),
 'nosort': ('src/build.jl', '        sort!(wires)\n', ''),
 'descriptor_key': ('src/descriptor.jl', '(from = _terminal_endpoint(p), to = _terminal_endpoint(c)) for (p, c) in d.wires])',
           '(from = _terminal_endpoint(p), to = _terminal_endpoint(c)) for (p, c) in d.wires], classification = "real")'),
 'no_ladder': ('src/diagnostics.jl', '(§5.5); if a member\'s stage 2 " *\n    "does not use its input on the loop, narrow that member\'s contract or split it (§5.4)"',
           '(§5.5)" *\n    ""'),
}
act,name=sys.argv[1],sys.argv[2]
f,old,new=M[name]
os.makedirs(B,exist_ok=True)
bk=B+f.replace('/','_')
if act=='apply':
    s=open(W+f).read(); assert s.count(old)==1, 'no unique match'
    shutil.copy(W+f,bk); open(W+f,'w').write(s.replace(old,new)); print('applied',name)
else:
    shutil.copy(bk,W+f); os.remove(bk); print('reverted',name)
