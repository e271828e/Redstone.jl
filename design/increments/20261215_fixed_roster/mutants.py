# Each mutant is applied alone to a copy of the worktree, and the named files run.
import subprocess,shutil,os,re,sys
wt=os.path.abspath(sys.argv[1]); mt=wt+"_mutant"   # the worktree to copy
M=[
("guard admits initialized","src/diagnostics.jl","const ROSTER_LEGAL = (:built, :stopped)","const ROSTER_LEGAL = (:built, :initialized, :stopped)","roster"),
("index ignores the inherited schemas","src/sim.jl","trc, length(inherited))","trc, 0)","trace"),
("inherited schemas dropped","src/sim.jl","schemas = vcat(inherited, _writer_schemas(sim.plane))","schemas = _writer_schemas(sim.plane)","trace"),
("caller's recording grown in place","src/sim.jl","schemas = vcat(inherited, _writer_schemas(sim.plane))","schemas = append!(inherited, _writer_schemas(sim.plane))","trace"),
("roster change appends to the closed trace","src/sim.jl","    deleteat!(plane.roster, slot)\n","    deleteat!(plane.roster, slot)\n    sim.run.trace === nothing || append!(sim.run.trace.schemas, _writer_schemas(plane))\n","trace"),
("a door skips a thunk already compiled","src/roster.jl","    for (i, entry) in enumerate(plane.roster)\n","    for (i, entry) in enumerate(plane.roster)\n        entry.drain === _no_drain || continue\n","trace"),
("restore = false inherits no schemas","src/sim.jl","_enter_checkpoint!(sim, cp, trc.schemas, feed,","_enter_checkpoint!(sim, cp, restore ? trc.schemas : Pair{String,Vector{Symbol}}[], feed,","trace"),
("pending batch carried over","src/roster.jl","    @lock index.lock begin\n        empty!(index.incumbents)\n","    old = plane.harness\n    @lock index.lock begin\n        empty!(index.incumbents)\n","roster"),
("step! clears the stop word","src/sim.jl","    _assert_advanceable(sim, :step!)\n    # own keywords","    _assert_advanceable(sim, :step!)\n    @atomic control.stop_issuer = nothing\n    # own keywords","roster"),
("no message of its own","src/diagnostics.jl","    d.status === :initialized ?     #","    d.status === :never ?     #","diagnostics"),
]
for name,f,o,n,tests in M:
    shutil.rmtree(mt,ignore_errors=True); shutil.copytree(wt,mt,ignore=shutil.ignore_patterns(".git"))
    s=open(f"{mt}/{f}").read(); assert s.count(o)==1,(name,s.count(o)); s=s.replace(o,n)
    if name.startswith("pending"):
        o2="                                              if !haskey(index.incumbents, f)])\n    end\n    nothing"
        assert s.count(o2)==1
        s=s.replace(o2,"""                                              if !haskey(index.incumbents, f)])
        taken = @atomic old.cell.pending
        if taken !== nothing
            kept = [old.faces[i] => taken[].staged[i] for i in 1:length(old.faces)
                    if taken[].mask[i] && !haskey(index.incumbents, old.faces[i])]
            batch = _normalize(plane.harness, kept, index, plane.harness_diag; layout)
            batch === nothing || stage_batch!(plane.harness, batch)
        end
    end
    nothing""")
    open(f"{mt}/{f}","w").write(s)
    r=subprocess.run(["julia","-t","auto","--startup-file=no","--project=test","test/runtests.jl",*tests.split()],cwd=mt,capture_output=True,text=True,timeout=900)
    out=r.stdout+r.stderr
    tot=re.findall(r"^Redstone:.*$",out,re.M)
    print(f"{'RED' if r.returncode else 'SURVIVED'} | {name} | {tests} | {tot[-1] if tot else out[-400:]}",flush=True)
    for l in re.findall(r"^.*(?:Test Failed|Error During Test) at .*$",out,re.M)[:4]: print("    ",l.split('/test/')[-1],flush=True)
shutil.rmtree(mt,ignore_errors=True)
