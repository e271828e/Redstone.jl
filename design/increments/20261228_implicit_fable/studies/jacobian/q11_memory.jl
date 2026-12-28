include("models.jl"); include("jac.jl")
using Printf
blocks(ex) = sum(sizeof, values(ex.table.blocks); init = 0) + sizeof(ex.xbuf) + sizeof(ex.ẋbuf)
@printf("%-13s %4s | %10s %10s %6s | %10s %10s | %10s %10s | %9s %8s %7s\n", "model", "n", "buf f64 B", "buf dual B", "ratio", "exec f64", "exec dual", "act f64", "act dual", "J B", "plan B", "MB both")
for (name, make) in probe_models()
    m = make().model; ex = m.executor; d = _scratch(m, D8).executor; n = length(ex.xbuf); p = LiftPlan(m)
    # the executor without its activation, which the build owns and shares; the components' own data is counted once in each
    body(e) = Base.summarysize((e.table, e.xbuf, e.ẋbuf, e.bodies, e.events, e.sstores, e.mstores))
    @printf("%-13s %4d | %10d %10d %6.2f | %10d %10d | %10d %10d | %9d %8d %7.2f\n", name, n, blocks(ex), blocks(d), blocks(d) / blocks(ex), body(ex), body(d),
            Base.summarysize(ex.act), Base.summarysize(d.act), 8n^2, Base.summarysize((p.plain, p.lifted)), (body(d) + Base.summarysize(d.act)) / 1e6)
end
