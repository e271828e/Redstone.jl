using Test
const REPO = ARGS[1]
include(joinpath(REPO, "test", "repl.jl")); include(joinpath(REPO, "test", "utils.jl"))
sim = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
init!(sim, set(u = (in = 1.0,)))
run!(sim; t_end = 1.0)
snaps = logged(sim)
@show length(snaps) [s.frame for s in snaps]
@show snaps[end].store == latest(sim).store
@show signal(snaps[end], "c", :q) == signal(latest(sim), "c", :q)
@show snaps[end].status.writers == latest(sim).status.writers
s = series(sim, reads(q = get_output("c", :q), q2 = get_output("c", "q[2]")))
@show s.q2 == getindex.([signal(x, "c", :q) for x in snaps], 2)
# thinning
sim2 = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
init!(sim2, set(u = (in = 0.0,)); log_max = 8)
ok = true
for k in 1:128
    step!(sim2; frames = 1)
    fr = [x.frame for x in logged(sim2)]
    global ok &= fr[1] == 0 && fr[end] == k && issorted(fr) && allunique(fr) && sim2.run.log.live ≤ 8
end
@show ok sim2.run.log.stride [x.frame for x in logged(sim2)]
# selection
sim3 = Simulation(fed(VectorPlant(), "u"); Δt_frame = 1//10)
init!(sim3, set(u = (in = 1.0,)); log = reads(qq = get_output("c", :q)))
run!(sim3; t_end = 1.0)
s3 = series(sim3, reads(q = get_output("c", :q)))
@show s3.q == s.q s3.frame
@show try series(sim3, reads(p = get_output("c", :power))) catch err; err end
@show try logged(sim3) catch err; err end
show(stdout, MIME"text/plain"(), sim3); println()
