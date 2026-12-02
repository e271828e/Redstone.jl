# usage: python3 mutant.py apply NAME ; revert is `git checkout -- <file>` in the worktree
import sys
W='/Users/miguel/.julia/dev/Redstone.jl-worktrees/drop_cycle_classification_review/'
HOP_FN = '''
function _mutant_routes(@nospecialize(comp), decl::Decls, face::Symbol)
    try
        ins = keyed_ins(decl)
        all(T -> T === Float64, values(ins)) || return true
        base = NamedTuple{keys(ins)}(ntuple(_ -> 0.0, length(ins)))
        bumped = merge(base, NamedTuple{(face,)}((1.0,)))
        y_direct(comp, (; u = base)) != y_direct(comp, (; u = bumped))
    catch
        true
    end
end

"""
The `Outputs` (§9.1, D-253, D-261)'''
M={
 # _outputs evaluates hops again: an edge whose face stage 2 does not route is dropped
 'hop_eval': [('src/build.jl', '            haskey(stage1[producer_ci], producer_port) && continue\n            push!(dependencies[ci], producer_ci)',
               '            haskey(stage1[producer_ci], producer_port) && continue\n            _mutant_routes(entry.instance, decls[ci], face) || continue\n            push!(dependencies[ci], producer_ci)'),
              ('src/build.jl', '\n"""\nThe `Outputs` (§9.1, D-253, D-261)', HOP_FN)],
 'format1': [('src/descriptor.jl', 'const DESCRIPTOR_FORMAT = (major = 2, minor = 0)', 'const DESCRIPTOR_FORMAT = (major = 1, minor = 0)')],
 # the stall never throws
 'nothrow': [('src/build.jl', '    isempty(remaining) ||\n        throw(DiagnosticError(_cycle_diagnostics(structure, edges, remaining)))\n', '')],
 # Tarjan: a completed SCC's index lowers the low-link (on-stack check dropped)
 'tarjan_cross': [('src/build.jl', '            elseif successor in on_stack\n                low[node] = min(low[node], index[successor])',
                   '            else\n                low[node] = min(low[node], index[successor])')],
 # the residue reported as one cluster (D-012's rejected shape)
 'one_cluster': [('src/build.jl', '    for scc in _tarjan(nodes, successors)\n', '    for scc in [nodes]\n')],
 # an interrupt in user code is framed instead of passing
 'frame_interrupt': [('src/declare.jl', '    err isa DiagnosticError || err isa InternalInvariant || err isa InterruptException\n',
                      '    err isa DiagnosticError || err isa InternalInvariant\n')],
 # the message's last clause gone (re-run of the record's no_ladder)
 'no_ladder': [('src/diagnostics.jl', '(§5.5); if a member\'s stage 2 " *\n    "does not use its input on the loop, narrow that member\'s contract or split it (§5.4)"', '(§5.5)"')],
}
name=sys.argv[2]
for f,old,new in M[name]:
    s=open(W+f).read(); assert s.count(old)==1, ('no unique match', name, f)
    open(W+f,'w').write(s.replace(old,new))
print('applied',name)
