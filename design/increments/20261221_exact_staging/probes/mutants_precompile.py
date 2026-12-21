exec(open('/Users/miguel/.julia/dev/Redstone.jl-worktrees/exact_staging/probes/mutants.py').read().split("M=[\n")[0])
exec("M=[('no_workload_stage',[('src/precompile.jl','    stage!(sim, \"disturbance\" => 0.1)\\n','')],['precompile'])]")
src=open('/Users/miguel/.julia/dev/Redstone.jl-worktrees/exact_staging/probes/mutants.py').read()
exec(src[src.index("names=set("):])
