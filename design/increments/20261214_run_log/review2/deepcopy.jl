include("defs.jl")
const H = Ref{Any}(nothing)
@noinline function make()
    s = Simulation(small(); Δt_frame = 1//10); init!(s; log_max = 1000); step!(s; frames = 50)
    H[] = s
    c = deepcopy(s)
    m = Redstone.LOG_MAPPED[]
    c, m
end
c, m = make()
println("count after deepcopy unchanged: ", Redstone.LOG_MAPPED[] == m)
println("copy's arrays mapped? ", typeof(c.run.log.pages[1].stamps))
before = Redstone.series(c, Redstone.reads(v = Redstone.get_output("w1", :v))).boundary
H[] = nothing; GC.gc(); GC.gc()
println("count after original dropped: ", Redstone.LOG_MAPPED[], " (was ", m, ")")
after = Redstone.series(c, Redstone.reads(v = Redstone.get_output("w1", :v))).boundary
println("copy reads after original freed: ", before == after, " n=", length(after))
step!(c; frames = 3000)
println("copy steps past its bound: ", Redstone.lifecycle(c), " mapped ", Redstone.LOG_MAPPED[])
init!(c); println("copy reopened, mapped ", Redstone.LOG_MAPPED[])
c = nothing; GC.gc(); GC.gc(); println("all dropped, mapped ", Redstone.LOG_MAPPED[], " kept ", Redstone.LOG_KEPT[])
