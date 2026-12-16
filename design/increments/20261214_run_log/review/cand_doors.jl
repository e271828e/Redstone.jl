# Does each door's collection free the log it replaced? And under a held lock?
include(joinpath(@__DIR__, "cand_setup.jl"))
const R2 = Redstone
total = Int(Sys.total_memory())
arm() = (R2.LOG_KEPT[] = R2.LOG_MAPPED[] - total ÷ 16)
step!(sim; frames = 20)
trc0 = trace(sim)
@noinline function check(name, door)
    old = R2._reservation_bytes(sim.run.log)
    arm(); before = R2.LOG_MAPPED[]
    door()
    new = R2._reservation_bytes(sim.run.log)
    after = R2.LOG_MAPPED[]
    println(rpad(name, 10), " freed old: ", after <= before - old + new, "  (before $before after $after old $old new $new) kept==mapped ", R2.LOG_KEPT[] == after)
end
check("init!", () -> init!(sim, set(u = (in = 1.0,))))
step!(sim; frames = 5)
check("overlay!", () -> overlay!(sim, set(u = (in = 2.0,))))
step!(sim; frames = 5)
cp = checkpoint(sim)
check("restore!", () -> restore!(sim, cp))
check("replay!", () -> replay!(sim, trc0))
step!(sim; frames = 3)
# finalizers inhibited: a door inside a held lock
l = ReentrantLock()
old = R2._reservation_bytes(sim.run.log); arm(); before = R2.LOG_MAPPED[]
lock(l) do
    init!(sim, set(u = (in = 3.0,)))
    println("under lock: mapped ", R2.LOG_MAPPED[], " (before $before) kept ", R2.LOG_KEPT[])
end
GC.safepoint(); yield()
println("after unlock: mapped ", R2.LOG_MAPPED[], " kept ", R2.LOG_KEPT[], " kept<=mapped ", R2.LOG_KEPT[] <= R2.LOG_MAPPED[])
# a held exception that captured a log array survives the door, and still reads
err = try; sim.run.log.order[0]; catch e; e; end
init!(sim, set(u = (in = 4.0,))); arm(); init!(sim, set(u = (in = 5.0,)))
println("held exception reads: ", length(err.a), " first ", err.a[1])
